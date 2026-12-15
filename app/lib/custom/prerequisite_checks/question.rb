module PrerequisiteChecks
  # A yes/no question. Answers are always stored as "yes" or "no",
  # whatever the language of the page.
  class Question
    OPTIONS = %w[yes no].freeze

    attr_reader :id, :show_if, :blocking_answer, :warning_answer

    def initialize(config, definition:)
      @id = config.fetch("id").to_s
      @show_if = (config["show_if"] || {}).to_h { |question_id, answer| [question_id.to_s, answer.to_s] }
      @blocking_answer = config["blocking_answer"]&.to_s
      @warning_answer = config["warning_answer"]&.to_s
      @definition = definition
    end

    def options
      OPTIONS
    end

    def shown_for?(answers)
      show_if.all? { |question_id, answer| answers[question_id] == answer }
    end

    def blocks?(answer)
      blocking_answer.present? && answer == blocking_answer
    end

    # A warning answer shows a hint but, unlike a blocking answer, lets the
    # user continue.
    def warns?(answer)
      warning_answer.present? && answer == warning_answer
    end

    def text
      @definition.question_text(id)
    end

    def blocked_message
      @definition.stop_message(id)
    end

    def warning_message
      @definition.warning_message(id)
    end

    def option_label(option)
      I18n.t("custom.prerequisite_checks.answers.#{option}")
    end
  end
end
