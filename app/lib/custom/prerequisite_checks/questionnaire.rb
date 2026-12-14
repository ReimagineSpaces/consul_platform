module PrerequisiteChecks
  # Walks the questions in order, the same way the browser does
  # (app/assets/javascripts/custom/prerequisite_checks.js):
  #
  # * a question is shown when its `show_if` conditions match the answers
  #   given so far and every earlier shown question has been answered;
  # * answers to questions that are not shown are ignored;
  # * a blocking answer stops the walk.
  class Questionnaire
    State = Struct.new(:visible, :answers, :blocking_question, :complete, keyword_init: true) do
      def blocked?
        blocking_question.present?
      end

      def complete?
        complete
      end

      def visible?(question)
        visible.include?(question)
      end
    end

    attr_reader :questions

    def initialize(questions)
      @questions = questions
    end

    def evaluate(raw_answers)
      raw_answers = (raw_answers || {}).to_h.transform_keys(&:to_s).transform_values(&:to_s)
      visible = []
      answers = {}

      questions.each do |question|
        next unless question.shown_for?(answers)

        visible << question
        answer = raw_answers[question.id]

        unless question.options.include?(answer)
          return State.new(visible: visible, answers: answers, blocking_question: nil, complete: false)
        end

        answers[question.id] = answer

        if question.blocks?(answer)
          return State.new(visible: visible, answers: answers, blocking_question: question, complete: false)
        end
      end

      State.new(visible: visible, answers: answers, blocking_question: nil, complete: true)
    end
  end
end
