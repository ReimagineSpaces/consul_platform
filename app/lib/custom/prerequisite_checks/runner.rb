module PrerequisiteChecks
  class Runner
    attr_reader :definition, :answers, :latitude, :longitude, :zoom

    def initialize(definition, answers:, latitude: nil, longitude: nil, zoom: nil)
      @definition = definition
      @answers = answers
      @latitude = latitude
      @longitude = longitude
      @zoom = zoom
    end

    def call
      state = definition.questionnaire.evaluate(answers)
      @question_criteria = warned_questions(state)

      if state.blocked?
        question = state.blocking_question
        return build_result([criterion(question.id, "fail", question.blocked_message,
                                       default_label: question.text)])
      end

      raise Error, "Questionnaire is incomplete" unless state.complete?

      @question_criteria = answered_questions(state)

      if definition.spatial?
        spatial_result
      else
        build_result([])
      end
    end

    private

      def spatial_result
        raise Error, "Location is missing" if latitude.nil? || longitude.nil?

        store = definition.store
        coverage = store.coverage_at(latitude, longitude)

        if coverage.nil?
          message = I18n.t("custom.prerequisite_checks.result.outside_coverage")
          return build_result(definition.criteria.map do |id|
            criterion(id, "unknown", message)
          end)
        end

        features = store.features_at(latitude, longitude, tolerance_m: definition.tolerance_m)
        build_result(spatial_criteria(features), data_version: data_version(coverage, features))
      rescue StoreError => e
        Rails.logger.warn("[PrerequisiteChecks] #{definition.key}: #{e.message}")
        message = I18n.t("custom.prerequisite_checks.result.unavailable_message")
        build_result(definition.criteria.map do |id|
          criterion(id, "unavailable", message)
        end)
      end

      def spatial_criteria(features)
        by_criterion = features.group_by { |feature| feature["criterion_id"].to_s }

        definition.criteria.map do |id|
          required = definition.criterion_rule(id) == "require"
          hits = Array(by_criterion[id])

          if hits.empty?
            no_hit_criterion(id, required)
          else
            worst = hits.max_by { |feature| SEVERITY.fetch(normalize_status(feature["status"], required)) }
            status = normalize_status(worst["status"], required)
            criterion(id, status, definition.criterion_message(id, status, worst["message_key"], worst))
          end
        end
      end

      # exclude: nothing restricts this place. require: the place is not in
      # any allowed area (message "outside", otherwise the "fail" message).
      def no_hit_criterion(id, required)
        if required
          message = definition.criterion_message(id, "outside") || definition.criterion_message(id, "fail")
          criterion(id, "fail", message)
        else
          criterion(id, "pass", definition.criterion_message(id, "pass"))
        end
      end

      # exclude: a polygon always speaks against the proposal ("fail", or
      # "warn" for anything else, so unexpected values never turn into a
      # "pass"). require: a polygon is an allowed area ("pass" or no status),
      # which can still carry "warn" or "fail".
      def normalize_status(status, required)
        case status.to_s
        when "fail" then "fail"
        when "pass", "" then required ? "pass" : "warn"
        else "warn"
        end
      end

      def data_version(coverage, features)
        ([coverage["data_version"]] + features.map { |feature| feature["data_version"] }).compact.max
      end

      # Questions that could have stopped the check were answered the right
      # way: list them as met, like the page announced before the check.
      # Questions answered with their warning_answer: list them as a warning.
      # In the order of the questions.
      def answered_questions(state)
        definition.questions.filter_map do |question|
          next unless state.visible?(question)

          if question.warns?(state.answers[question.id])
            criterion(question.id, "warn", question.warning_message, default_label: question.text)
          elsif question.blocking_answer
            criterion(question.id, "pass", default_label: question.text)
          end
        end
      end

      # Warnings given before a later question stopped the check.
      def warned_questions(state)
        answered_questions(state).select { |criterion| criterion.status == "warn" }
      end

      def criterion(id, status, message = nil, default_label: nil)
        Criterion.new(id: id, status: status, message: message,
                      label: definition.criterion_label(id, default: default_label))
      end

      def build_result(criteria, data_version: nil)
        Result.new(criteria: Array(@question_criteria) + criteria, data_version: data_version,
                   latitude: latitude, longitude: longitude, zoom: zoom)
      end
  end
end
