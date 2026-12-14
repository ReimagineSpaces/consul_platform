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

      if state.blocked?
        question = state.blocking_question
        return build_result([criterion(question.id, "fail", question.blocked_message,
                                       default_label: question.text)])
      end

      raise Error, "Questionnaire is incomplete" unless state.complete?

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
          worst = Array(by_criterion[id]).max_by do |feature|
            SEVERITY.fetch(normalize_status(feature["status"]))
          end

          if worst
            criterion(id, normalize_status(worst["status"]), localized_message(worst))
          else
            criterion(id, "pass")
          end
        end
      end

      # Anything in the data that is not a clear "fail" is shown as a warning,
      # so unexpected values never turn into a "pass".
      def normalize_status(status)
        status.to_s == "fail" ? "fail" : "warn"
      end

      def localized_message(feature)
        feature["message_#{I18n.locale}"].presence ||
          feature["message_#{I18n.default_locale}"].presence ||
          feature["message_de"].presence ||
          feature["message_en"]
      end

      def data_version(coverage, features)
        ([coverage["data_version"]] + features.map { |feature| feature["data_version"] }).compact.max
      end

      def criterion(id, status, message = nil, default_label: nil)
        Criterion.new(id: id, status: status, message: message,
                      label: definition.criterion_label(id, default: default_label))
      end

      def build_result(criteria, data_version: nil)
        Result.new(criteria: criteria, data_version: data_version,
                   latitude: latitude, longitude: longitude, zoom: zoom)
      end
  end
end
