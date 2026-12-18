load Rails.root.join("app", "models", "proposal.rb")

class Proposal
  TEMPLATE_TAG_NAME = "proposal_template".freeze

  scope :templates,     -> { tagged_with(TEMPLATE_TAG_NAME) }
  # Built from the taggings on its own: `templates` called inside this scope
  # would inherit the conditions, order and LIMIT/OFFSET of the query it is
  # chained to, so from page 2 of a list on templates were not excluded.
  scope :not_templates, -> { where.not(id: template_ids) }
  scope :active_templates, -> { templates.where(retired_at: nil) }

  before_validation :apply_prerequisite_check_key
  validate :prerequisite_check_key_exists

  # Ids of all templates, hidden ones included (case-insensitive, like
  # tagged_with).
  def self.template_ids
    ActsAsTaggableOn::Tagging.joins(:tag)
                             .where(taggable_type: "Proposal", context: "tags")
                             .where("LOWER(tags.name) = ?", TEMPLATE_TAG_NAME)
                             .select(:taggable_id)
  end

  def template?
    tag_list.include?(TEMPLATE_TAG_NAME)
  end

  def mark_as_template!
    tag_list.add(TEMPLATE_TAG_NAME)
    save!
  end

  def unmark_as_template!
    tag_list.remove(TEMPLATE_TAG_NAME)
    save!
  end

  def template_active?
    template? && retired_at.nil?
  end

  def toggle_template_active!
    if retired_at.nil?
      update!(retired_at: Time.current, retired_reason: "other")
    else
      update!(retired_at: nil, retired_reason: nil)
    end
  end

  # Prerequisite check of a template (see config/prerequisite_checks.yml),
  # stored as the internal tag "check:<key>". Set from the admin form; the
  # tag list typed by admins never changes it.
  def prerequisite_check_key
    defined?(@prerequisite_check_key) ? @prerequisite_check_key : PrerequisiteChecks.key_for(self)
  end

  def prerequisite_check_key=(key)
    @prerequisite_check_key = key.to_s.strip.presence
  end

  # Tags to display publicly (excluding the internal template and
  # prerequisite check tags)
  def public_tag_list
    tag_list.reject { |t| t == TEMPLATE_TAG_NAME || PrerequisiteChecks.internal_tag?(t) }
  end

  private

    def apply_prerequisite_check_key
      return unless defined?(@prerequisite_check_key)

      tag_list.remove(tag_list.select { |tag| PrerequisiteChecks.internal_tag?(tag) })
      tag_list.add("#{PrerequisiteChecks::TAG_PREFIX}#{@prerequisite_check_key}") if @prerequisite_check_key
    end

    def prerequisite_check_key_exists
      return unless defined?(@prerequisite_check_key) && @prerequisite_check_key
      return if PrerequisiteChecks.find(@prerequisite_check_key)

      errors.add(:prerequisite_check_key, :inclusion)
    end
end
