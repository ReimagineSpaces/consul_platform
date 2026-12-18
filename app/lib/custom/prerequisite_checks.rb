# Prerequisite checks run before a user creates a proposal from a template.
#
# Where a check's configuration comes from:
#
# * config/prerequisite_checks.yml: which checks exist, their criteria, the
#   default questions and the default (dummy) geodata;
# * content blocks named "prerequisite_check_<key>" (Admin -> Site
#   customization -> Content blocks): questions, question flow and texts,
#   editable by admins. See PrerequisiteChecks::BlockConfig;
# * settings "prerequisite_checks.<key>.constraints_url" and
#   ".coverage_url" (Admin -> Settings -> Map): ArcGIS layers replacing the
#   default geodata.
#
# None of this needs database changes: content blocks and settings are
# existing Consul tables.
module PrerequisiteChecks
  TAG_PREFIX = "check:".freeze
  CONTENT_BLOCK_PREFIX = "prerequisite_check_".freeze
  CONFIG_PATH = Rails.root.join("config", "prerequisite_checks.yml")
  TOKEN_PURPOSE = :proposal_prerequisite_check
  TOKEN_LIFETIME = 2.hours
  SEVERITY = { "pass" => 0, "unknown" => 1, "unavailable" => 1, "warn" => 2, "fail" => 3 }.freeze

  class Error < StandardError; end
  class StoreError < Error; end

  # Answers in config/prerequisite_checks.yml and in content blocks can be
  # written as ja/nein, yes/no or unquoted (YAML reads yes/no as booleans).
  ANSWERS = {
    "yes" => [true, "yes", "ja", "j", "y"],
    "no" => [false, "no", "nein", "n"]
  }.freeze

  # "yes", "no", or nil for anything else.
  def self.normalize_answer(answer)
    value = answer.is_a?(String) ? answer.strip.downcase : answer
    ANSWERS.find { |_, values| values.include?(value) }&.first
  end

  # A new Definition each time: content blocks and settings may change
  # between requests, while the YAML file is read only once.
  def self.find(key)
    config = configs[key.to_s]
    Definition.new(key, config) if config
  end

  def self.keys
    configs.keys
  end

  def self.name_for(key)
    I18n.t("custom.prerequisite_checks.checks.#{key}", default: key.to_s.humanize)
  end

  # For the admin form: [["Mikro-Wald (Testdaten)", "mikro_wald"], ...]
  def self.options_for_select
    keys.map { |key| [name_for(key), key] }
  end

  # Check keys are lowercase. The tag may not be: tags are looked up case
  # insensitively, so saving "check:abc" reuses an existing tag "check:Abc".
  def self.key_for(template)
    tag = template.tag_list.find { |name| name.start_with?(TAG_PREFIX) }
    tag&.delete_prefix(TAG_PREFIX)&.strip&.downcase
  end

  def self.for_template(template)
    key = key_for(template)
    find(key) if key.present?
  end

  def self.internal_tag?(tag)
    tag.start_with?(TAG_PREFIX)
  end

  def self.content_block_name(key)
    "#{CONTENT_BLOCK_PREFIX}#{key}"
  end

  def self.key_for_content_block(name)
    name.to_s.delete_prefix(CONTENT_BLOCK_PREFIX) if name.to_s.start_with?(CONTENT_BLOCK_PREFIX)
  end

  def self.content_block_names
    keys.map { |key| content_block_name(key) }
  end

  def self.setting_keys(key)
    %w[constraints_url coverage_url].map { |name| "prerequisite_checks.#{key}.#{name}" }
  end

  def self.configs
    if Rails.env.development?
      load_configs
    else
      @configs ||= load_configs
    end
  end

  def self.load_configs
    config = YAML.safe_load_file(CONFIG_PATH, aliases: true) || {}
    config.fetch("checks", {}).transform_keys(&:to_s)
  end

  # Signed proof that a user went through the check for a template. The
  # proposal form only prefills from a template that needs a check when it
  # gets a valid token, and takes the location from the token.
  def self.generate_token(template, latitude: nil, longitude: nil, zoom: nil)
    verifier.generate(
      { "template_id" => template.id, "latitude" => latitude, "longitude" => longitude, "zoom" => zoom },
      purpose: TOKEN_PURPOSE,
      expires_in: TOKEN_LIFETIME
    )
  end

  def self.verify_token(token, template)
    return if token.blank?

    data = verifier.verified(token, purpose: TOKEN_PURPOSE)
    data if data.is_a?(Hash) && data["template_id"] == template.id
  rescue ActiveSupport::MessageVerifier::InvalidSignature
    nil
  end

  def self.verifier
    Rails.application.message_verifier(:proposal_prerequisite_checks)
  end
end
