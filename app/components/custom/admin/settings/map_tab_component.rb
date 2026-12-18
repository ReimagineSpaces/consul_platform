load Rails.root.join("app", "components", "admin", "settings", "map_tab_component.rb")

class Admin::Settings::MapTabComponent
  alias_method :consul_settings, :settings

  # Adds the ArcGIS layer URLs of the prerequisite checks. Settings that do
  # not exist yet are created by `rake settings:add_new_settings`, which
  # Consul runs on every deploy.
  #
  # Labels: settings.prerequisite_checks.<key>.* in
  # config/locales/custom/*/prerequisite_checks.yml. Add them here too for
  # each new check, so the i18n spec knows they are used:
  # i18n-tasks-use t("settings.prerequisite_checks.mikro_wald.constraints_url")
  # i18n-tasks-use t("settings.prerequisite_checks.mikro_wald.constraints_url_description")
  # i18n-tasks-use t("settings.prerequisite_checks.mikro_wald.coverage_url")
  # i18n-tasks-use t("settings.prerequisite_checks.mikro_wald.coverage_url_description")
  # i18n-tasks-use t("settings.prerequisite_checks.abpflastern.constraints_url")
  # i18n-tasks-use t("settings.prerequisite_checks.abpflastern.constraints_url_description")
  # i18n-tasks-use t("settings.prerequisite_checks.abpflastern.coverage_url")
  # i18n-tasks-use t("settings.prerequisite_checks.abpflastern.coverage_url_description")
  def settings
    check_settings = PrerequisiteChecks.keys.flat_map { |key| PrerequisiteChecks.setting_keys(key) }
    existing = Setting.where(key: check_settings).pluck(:key)
    consul_settings + check_settings.select { |key| existing.include?(key) }
  end
end
