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
    attr_reader :key, :criteria, :tolerance_m

    def initialize(key, config)
      @key = key.to_s
      @yaml_questions = Array(config["questions"])
      @criteria = Array(config["criteria"]).map(&:to_s)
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

    def criterion_label(id, default: nil)
      block_text(:criterion_label, id) ||
        I18n.t("custom.prerequisite_checks.criteria.#{id}", default: default || id.to_s.humanize)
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

      def default_locale
        Setting.default_locale.to_s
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
