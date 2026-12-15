# The result box on the check page. Without a result it lists what will be
# checked, in a neutral style and without actions ("pending").
class PrerequisiteChecks::ResultComponent < ApplicationComponent
  CALLOUT_CLASSES = {
    "pending" => "prerequisite-check-pending",
    "pass" => "success",
    "warn" => "warning",
    "unknown" => "warning",
    "unavailable" => "warning",
    "fail" => "alert"
  }.freeze

  ICONS = { "pending" => "",
            "pass" => "✓",
            "warn" => "!",
            "unknown" => "?",
            "unavailable" => "?",
            "fail" => "✕" }.freeze

  attr_reader :definition, :template, :result, :proposal_token

  def initialize(definition:, template:, result: nil, proposal_token: nil, state: nil,
                 hidden: false)
    @definition = definition
    @template = template
    @result = result
    @proposal_token = proposal_token
    @state = state
    @hidden = hidden
  end

  private

    def pending?
      result.nil?
    end

    def status
      pending? ? "pending" : result.status
    end

    def criteria
      pending? ? definition.pending_criteria : result.criteria
    end

    def section_attributes
      {
        class: ["prerequisite-check-result", "callout", CALLOUT_CLASSES.fetch(status)],
        "aria-labelledby": title_id,
        "aria-live": ("polite" unless pending?),
        hidden: @hidden,
        data: {
          result_status: status,
          check_pending: (true if pending?),
          check_result: (true unless pending?)
        }
      }
    end

    def title_id
      "prerequisite-check-#{pending? ? "pending" : "result"}-title"
    end

    # Questions only count once they are asked; the page script hides the
    # others (see prerequisite_checks.js).
    def criterion_attributes(criterion)
      question = (definition.questions.find { |q| q.id == criterion.id } if pending?)

      {
        class: ["prerequisite-check-criterion", criterion.status],
        hidden: question.present? && @state.present? && !@state.visible?(question),
        data: { pending_question: question&.id }
      }
    end

    def icon(criterion_status)
      ICONS.fetch(criterion_status)
    end

    def status_label(criterion_status)
      t("custom.prerequisite_checks.result.status.#{criterion_status}")
    end

    def create_proposal_path
      new_proposal_path(template_id: template.id, check_token: proposal_token)
    end
end
