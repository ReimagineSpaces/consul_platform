module PrerequisiteChecks
  # One check, combining the YAML file, the admin's content blocks and the
  # layer settings. Built per request (see PrerequisiteChecks.find).
  #
  # * The question flow (which questions, their order, show_if, stop_if)
  #   comes from the content block in the site's default language, or from
  #   the YAML file when there is no valid block.
  # * Texts come from the block in the current language, then the block in
  #   the default language, then the locale files.
  class Definition
    # exclude: the point must not be inside a polygon of the criterion
    #          (protected area); no polygon at the point -> pass.
    # require: the point must be inside a polygon of the criterion
    #          (footpath); no polygon at the point -> fail.
    # Every criterion must name its rule in config/prerequisite_checks.yml.
    RULES = %w[exclude require].freeze

    attr_reader :key, :criteria, :tolerance_m

    def initialize(key, config)
      @key = key.to_s
      # Several question sets can be combined: questions: [*set_a, *set_b]
      # (YAML aliases give a list of lists, so it is flattened).
      @yaml_questions = Array(config["questions"]).flatten
      duplicates = yaml_question_ids.tally.select { |_id, count| count > 1 }.keys
      if duplicates.any?
        raise Error, "Check #{key}: question ids used more than once: #{duplicates.join(", ")}"
      end

      validate_question_answers

      @criteria_config = normalize_criteria(config["criteria"])
      @criteria = @criteria_config.keys
      @criteria_config.each do |id, options|
        next if RULES.include?(options["rule"].to_s)

        raise Error, "Check #{key}, criterion #{id}: missing or unknown rule #{options["rule"].inspect} " \
                     "(allowed: #{RULES.join(", ")})"
      end
      @tolerance_m = config.fetch("tolerance_m", 0).to_f
      @store_config = config["store"]
      @block_configs = {}
    end

    def name
      PrerequisiteChecks.name_for(key)
    end

    def questions
      @questions ||= question_configs.map { |question| Question.new(question, definition: self) }
    end

    def question_ids
      question_configs.map { |question| question["id"].to_s }
    end

    def yaml_question_ids
      @yaml_questions.map { |question| question["id"].to_s }
    end

    def questionnaire
      Questionnaire.new(questions)
    end

    def spatial?
      @store_config.present? || layer_settings[:constraints_url].present?
    end

    def store
      return unless spatial?

      @store ||= if layer_settings[:constraints_url].present?
                   ArcgisStore.new({ "constraints_url" => layer_settings[:constraints_url],
                                     "coverage_url" => layer_settings[:coverage_url] })
                 else
                   Stores.build(@store_config)
                 end
    end

    def intro
      block_text(:intro) || I18n.t("custom.prerequisite_checks.show.intro")
    end

    def questions_title
      block_text(:questions_title) || I18n.t("custom.prerequisite_checks.show.questions_title")
    end

    def location_help
      block_text(:location_help) || I18n.t("custom.prerequisite_checks.show.location_help")
    end

    def question_text(id)
      block_text(:question_text, id) ||
        I18n.t("custom.prerequisite_checks.questions.#{id}.text", default: id.to_s.humanize)
    end

    def stop_message(id)
      block_text(:stop_message, id) ||
        I18n.t("custom.prerequisite_checks.questions.#{id}.blocked",
               default: I18n.t("custom.prerequisite_checks.result.stopped"))
    end

    def warning_message(id)
      block_text(:warn_message, id) ||
        I18n.t("custom.prerequisite_checks.questions.#{id}.warning",
               default: I18n.t("custom.prerequisite_checks.result.question_warning"))
    end

    def criterion_label(id, default: nil)
      block_text(:criterion_label, id) ||
        I18n.t("custom.prerequisite_checks.criteria.#{id}", default: default || id.to_s.humanize)
    end

    def criterion_rule(id)
      @criteria_config.dig(id.to_s, "rule").to_s
    end

    def required_criteria
      criteria.select { |id| criterion_rule(id) == "require" }
    end

    # For the map: required areas are drawn as allowed areas.
    def map_layers
      store.map_layers.merge(required_criteria: required_criteria)
    end

    # The text shown next to a criterion that a feature of the geodata hits.
    # Features only carry codes: the message is looked up in
    # config/prerequisite_checks.yml by the feature's `message_key`, or by
    # its status ("fail"/"warn") when it has none.
    def criterion_message(id, status, message_key = nil)
      messages = @criteria_config.dig(id.to_s, "messages") || {}
      if message_key.present? && !messages.key?(message_key.to_s)
        Rails.logger.warn("[PrerequisiteChecks] #{key}: no message \"#{message_key}\" for criterion #{id}")
      end

      localize(messages[message_key.to_s] || messages[status.to_s])
    end

    def result_title(status)
      block_text(:result_text, status, :title) || I18n.t("custom.prerequisite_checks.result.title.#{status}")
    end

    def result_summary(status)
      block_text(:result_text, status,
                 :summary) || I18n.t("custom.prerequisite_checks.result.summary.#{status}")
    end

    # What the check looks at, shown before it runs: questions that can stop
    # it, then the geodata criteria.
    def pending_criteria
      blocking = questions.select(&:blocking_answer).map do |question|
        Criterion.new(id: question.id, status: "pending",
                      label: criterion_label(question.id, default: question.text))
      end
      spatial = spatial? ? criteria.map do |id|
        Criterion.new(id: id, status: "pending", label: criterion_label(id))
      end : []
      blocking + spatial
    end

    # The admin's block for a locale, or nil when there is none or it is
    # invalid (admins cannot save invalid blocks, but the YAML file may
    # change after a block was saved).
    def block_config(locale)
      locale = locale.to_s
      return @block_configs[locale] if @block_configs.key?(locale)

      body = SiteCustomization::ContentBlock.block_for(PrerequisiteChecks.content_block_name(key), locale)
      config = BlockConfig.new(body, definition: self, structure: locale == default_locale) if body.present?

      if config && !config.valid?
        Rails.logger.warn("[PrerequisiteChecks] Ignoring invalid content block for #{key} (#{locale}): " \
                          "#{config.errors.join("; ")}")
        config = nil
      end

      @block_configs[locale] = config
    end

    private

      def question_configs
        structure = block_config(default_locale)
        structure&.questions.presence || @yaml_questions
      end

      def block_text(method, *args)
        [I18n.locale, default_locale].uniq.each do |locale|
          text = block_config(locale)&.public_send(method, *args)
          return text if text.present?
        end
        nil
      end

      # blocking_answer and warning_answer must be quoted ("yes"/"no": YAML
      # reads a bare yes/no as true/false) and differ from each other.
      def validate_question_answers
        @yaml_questions.each do |question|
          answers = question.slice("blocking_answer", "warning_answer")
          answers.each do |name, answer|
            next if Question::OPTIONS.include?(answer)

            raise Error, "Check #{key}, question #{question["id"]}: #{name} must be " \
                         "\"yes\" or \"no\" (quoted), not #{answer.inspect}"
          end
          next unless answers.size == 2 && answers.values.uniq.size == 1

          raise Error, "Check #{key}, question #{question["id"]}: blocking_answer and warning_answer " \
                       "must be different"
        end
      end

      def default_locale
        Setting.default_locale.to_s
      end

      # criteria: { a: { rule: exclude, messages: { fail: { de: …, en: … } } } }
      def normalize_criteria(criteria)
        return {} if criteria.nil?
        raise Error, "Check #{key}: criteria must be a map of criterion ids" unless criteria.is_a?(Hash)

        criteria.to_h { |id, options| [id.to_s, options.is_a?(Hash) ? options : {}] }
      end

      def localize(texts)
        return texts.presence if texts.nil? || texts.is_a?(String)
        return unless texts.is_a?(Hash)

        texts[I18n.locale.to_s].presence || texts[default_locale].presence || texts.values.compact.first
      end

      def layer_settings
        @layer_settings ||= begin
                              constraints_key, coverage_key = PrerequisiteChecks.setting_keys(key)
                              { constraints_url: Setting[constraints_key],
                                coverage_url: Setting[coverage_key] }
                            end
      end
  end
end
