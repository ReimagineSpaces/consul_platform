load Rails.root.join("app", "models", "site_customization", "content_block.rb")

class SiteCustomization::ContentBlock
  # Adds one block per prerequisite check ("prerequisite_check_<key>") so
  # admins can edit the check's questions and texts. See
  # PrerequisiteChecks::BlockConfig for the format.
  consul_valid_blocks = VALID_BLOCKS
  remove_const(:VALID_BLOCKS)
  VALID_BLOCKS = (consul_valid_blocks + PrerequisiteChecks.content_block_names).freeze

  validate :valid_prerequisite_check_config

  def prerequisite_check_key
    PrerequisiteChecks.key_for_content_block(name)
  end

  private

    def valid_prerequisite_check_config
      definition = prerequisite_check_key && PrerequisiteChecks.find(prerequisite_check_key)
      return unless definition

      config = PrerequisiteChecks::BlockConfig.new(
        body,
        definition: definition,
        structure: locale.to_s == Setting.default_locale.to_s
      )
      config.errors.each { |message| errors.add(:body, message) }
    end
end
