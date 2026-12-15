module PrerequisiteChecks
  # The text of a "prerequisite_check_<key>" content block, written in YAML
  # by admins:
  #
  #   intro: "Bevor du deinen Vorschlag erstellst, ..."
  #   questions_title: "Fragen zu deinem Vorschlag"
  #   location_help: "Klicke auf die Karte, ..."
  #   questions:
  #     - id: private_property
  #       text: "Soll der Vorschlag auf einem Privatgrundstück umgesetzt werden?"
  #     - id: is_owner
  #       text: "Bist du die Eigentümerin?"
  #       show_if: { private_property: ja }
  #     - id: owner_consent
  #       text: "Hat die Eigentümerin zugestimmt, ...?"
  #       show_if: { private_property: ja, is_owner: nein }
  #       stop_if: nein
  #       stop_message: "Ohne Zustimmung der Eigentümerin ..."
  #     - id: carpark
  #       text: "Liegt unter der Fläche eine Tiefgarage?"
  #       warn_if: ja                                    # a hint, the check goes on
  #       warn_message: "Bitte sprich vor Beginn mit der Wasserbehörde."
  #   criteria:
  #     protected_area: "Schutzgebiete"
  #     owner_consent: "Zustimmung der Eigentümerin"   # questions with stop_if count as criteria too
  #   result:
  #     pending:
  #       title: "Diese Voraussetzungen werden geprüft"
  #       summary: "..."
  #     pass:
  #       title: "Voraussetzungen erfüllt"
  #
  # `result` takes a title and/or summary for each status (pending = before
  # the check, pass, warn, fail, unknown, unavailable).
  #
  # stop_if stops the check (the question becomes a criterion that fails);
  # warn_if only shows warn_message and lists the question as a warning in
  # the result. A question can have both, for different answers.
  #
  # Every key is optional; missing texts fall back to the locale files and a
  # missing question list to the YAML file. Answers can be written as
  # ja/nein or yes/no.
  #
  # The block in the site's default language defines the question flow
  # (`structure: true`). Blocks in other languages only translate: their
  # show_if/stop_if/warn_if are ignored and their question ids must exist in the
  # flow.
  class BlockConfig
    TOP_LEVEL_KEYS = %w[intro questions_title location_help questions criteria result].freeze
    RESULT_STATUSES = %w[pending pass warn fail unknown unavailable].freeze
    RESULT_KEYS = %w[title summary].freeze
    QUESTION_KEYS = %w[id text show_if stop_if stop_message warn_if warn_message].freeze
    ID_FORMAT = /\A[a-z0-9_]+\z/
    ANSWERS = {
      "yes" => [true, "yes", "ja", "j", "y"],
      "no" => [false, "no", "nein", "n"]
    }.freeze

    attr_reader :errors

    def self.dump(definition)
      data = {
        "intro" => definition.intro,
        "questions_title" => definition.questions_title,
        "location_help" => definition.location_help,
        "questions" => definition.questions.map { |question| dump_question(question) },
        "criteria" => definition.pending_criteria.to_h { |criterion| [criterion.id, criterion.label] },
        "result" => RESULT_STATUSES.index_with do |status|
          { "title" => definition.result_title(status), "summary" => definition.result_summary(status) }
        end
      }
      data.delete("location_help") unless definition.spatial?
      data.delete("criteria") if data["criteria"].empty?

      Psych.dump(data, line_width: -1).delete_prefix("---\n")
    end

    def self.dump_question(question)
      dumped = { "id" => question.id, "text" => question.text }
      dumped["show_if"] = question.show_if.transform_values do |answer|
        answer_label(answer)
      end if question.show_if.any?
      if question.blocking_answer
        dumped["stop_if"] = answer_label(question.blocking_answer)
        dumped["stop_message"] = question.blocked_message
      end
      if question.warning_answer
        dumped["warn_if"] = answer_label(question.warning_answer)
        dumped["warn_message"] = question.warning_message
      end
      dumped
    end

    def self.answer_label(answer)
      I18n.locale.to_s == "de" ? { "yes" => "ja", "no" => "nein" }.fetch(answer, answer) : answer
    end

    def initialize(body, definition:, structure:)
      @definition = definition
      @structure = structure
      @errors = []
      @data = parse(body)
      validate if errors.empty?
    end

    def valid?
      errors.empty?
    end

    def intro
      @data["intro"]
    end

    def location_help
      @data["location_help"]
    end

    def questions_title
      @data["questions_title"]
    end

    # Question configs for PrerequisiteChecks::Question, or nil when the
    # block has no question list (or only translates).
    def questions
      return unless @structure && @data["questions"]

      @data["questions"].map do |question|
        {
          "id" => question["id"],
          "show_if" => (question["show_if"] || {}).transform_values { |answer| normalize_answer(answer) },
          "blocking_answer" => question.key?("stop_if") ? normalize_answer(question["stop_if"]) : nil,
          "warning_answer" => question.key?("warn_if") ? normalize_answer(question["warn_if"]) : nil
        }
      end
    end

    def question_text(id)
      find_question(id)&.dig("text")
    end

    def stop_message(id)
      find_question(id)&.dig("stop_message")
    end

    def warn_message(id)
      find_question(id)&.dig("warn_message")
    end

    def criterion_label(id)
      @data.dig("criteria", id.to_s)
    end

    def result_text(status, part)
      @data.dig("result", status.to_s, part.to_s)
    end

    private

      def find_question(id)
        Array(@data["questions"]).find { |question| question["id"] == id.to_s }
      end

      def parse(body)
        data = YAML.safe_load(body.to_s)
        return {} if data.nil?
        return data if data.is_a?(Hash)

        error(:not_a_map)
        {}
      rescue Psych::SyntaxError => e
        error(:syntax, line: e.line, problem: e.problem)
        {}
      rescue Psych::Exception => e
        error(:syntax, line: "?", problem: e.message)
        {}
      end

      def validate
        (@data.keys - TOP_LEVEL_KEYS).each do |key|
          error(:unknown_key, key: key, allowed: TOP_LEVEL_KEYS.join(", "))
        end
        %w[intro questions_title location_help].each do |key|
          validate_text(@data[key], key) if @data.key?(key)
        end
        validate_questions if @data.key?("questions")
        validate_criteria if @data.key?("criteria")
        validate_result if @data.key?("result")
      end

      def validate_text(value, where)
        error(:not_text, where: where) unless value.is_a?(String) && value.strip.present?
      end

      def validate_questions
        questions = @data["questions"]
        return error(:questions_not_a_list) unless questions.is_a?(Array)
        return error(:no_questions) if questions.empty? && @structure

        seen = []
        questions.each_with_index do |question, index|
          where = I18n.t("custom.prerequisite_checks.block_config.question", number: index + 1)
          next error(:question_not_a_map, where: where) unless question.is_a?(Hash)

          id = question["id"]
          where = "#{where} (#{id})" if id.is_a?(String)
          validate_question(question, where, seen)
          seen << id
        end
      end

      def validate_question(question, where, previous_ids)
        (question.keys - QUESTION_KEYS).each do |key|
          error(:unknown_question_key, where: where, key: key, allowed: QUESTION_KEYS.join(", "))
        end

        id = question["id"]
        if !id.is_a?(String) || !ID_FORMAT.match?(id)
          error(:invalid_id, where: where)
        elsif previous_ids.include?(id)
          error(:duplicate_id, where: where, id: id)
        elsif !@structure && @definition.question_ids.exclude?(id)
          error(:unknown_translated_question, where: where, id: id, ids: @definition.question_ids.join(", "))
        end

        validate_text(question["text"], "#{where}: text")
        validate_question_flow(question, where, previous_ids) if @structure
      end

      def validate_question_flow(question, where, previous_ids)
        show_if = question["show_if"]
        if show_if && !show_if.is_a?(Hash)
          error(:show_if_not_a_map, where: where)
        elsif show_if
          show_if.each do |other_id, answer|
            error(:show_if_unknown_question, where: where,
                                             id: other_id) unless previous_ids.include?(other_id.to_s)
            error(:invalid_answer, where: "#{where}: show_if #{other_id}",
                                   value: answer) unless normalize_answer(answer)
          end
        end

        if question.key?("stop_if")
          error(:invalid_answer, where: "#{where}: stop_if",
                                 value: question["stop_if"]) unless normalize_answer(question["stop_if"])
          validate_text(question["stop_message"], "#{where}: stop_message")
        end

        validate_warning(question, where)
      end

      def validate_warning(question, where)
        return unless question.key?("warn_if")

        warning = normalize_answer(question["warn_if"])
        error(:invalid_answer, where: "#{where}: warn_if", value: question["warn_if"]) unless warning
        validate_text(question["warn_message"], "#{where}: warn_message")
        return unless warning && question.key?("stop_if") && normalize_answer(question["stop_if"]) == warning

        error(:same_stop_and_warn_answer, where: where)
      end

      def validate_criteria
        criteria = @data["criteria"]
        return error(:criteria_not_a_map) unless criteria.is_a?(Hash)

        allowed = allowed_criteria
        criteria.each do |id, label|
          error(:unknown_criterion, id: id, ids: allowed.join(", ")) if allowed.exclude?(id.to_s)
          validate_text(label, "criteria: #{id}")
        end
      end

      # Geodata criteria plus questions, which become a criterion when they
      # stop the check (labels default to the question text).
      def allowed_criteria
        # The default-language block defines the flow itself (or keeps the
        # YAML's); asking the definition would load this very block again.
        question_ids = if !@structure
                         @definition.question_ids
                       elsif @data["questions"].is_a?(Array)
                         @data["questions"].filter_map do |question|
                           question["id"].to_s if question.is_a?(Hash)
                         end
                       else
                         @definition.yaml_question_ids
                       end
        (@definition.criteria + question_ids).uniq
      end

      def validate_result
        result = @data["result"]
        return error(:result_not_a_map) unless result.is_a?(Hash)

        result.each do |status, texts|
          unless RESULT_STATUSES.include?(status.to_s)
            next error(:unknown_result_status, status: status, allowed: RESULT_STATUSES.join(", "))
          end
          next error(:result_status_not_a_map, status: status) unless texts.is_a?(Hash)

          texts.each do |part, text|
            if RESULT_KEYS.include?(part.to_s)
              validate_text(text, "result: #{status}: #{part}")
            else
              error(:unknown_result_key, status: status, key: part, allowed: RESULT_KEYS.join(", "))
            end
          end
        end
      end

      def normalize_answer(answer)
        value = answer.is_a?(String) ? answer.strip.downcase : answer
        ANSWERS.find { |_, values| values.include?(value) }&.first
      end

      def error(type, **)
        errors << I18n.t("custom.prerequisite_checks.block_config.errors.#{type}", **)
        nil
      end
  end
end
