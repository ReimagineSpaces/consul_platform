class PrerequisiteChecks::ResultComponent < ApplicationComponent
  CALLOUT_CLASSES = {
    "pass" => "success",
    "warn" => "warning",
    "unknown" => "warning",
    "unavailable" => "warning",
    "fail" => "alert"
  }.freeze

  ICONS = { "pass" => "✓", "warn" => "!", "unknown" => "?", "unavailable" => "?", "fail" => "✕" }.freeze

  attr_reader :result, :template, :proposal_token

  def initialize(result, template:, proposal_token: nil)
    @result = result
    @template = template
    @proposal_token = proposal_token
  end

  private

    def status
      result.status
    end

    def callout_class
      CALLOUT_CLASSES.fetch(status)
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
