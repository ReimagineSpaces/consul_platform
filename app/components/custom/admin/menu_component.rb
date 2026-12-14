load Rails.root.join("app", "components", "admin", "menu_component.rb")

class Admin::MenuComponent
  private

    alias_method :consul_default_links, :default_links

    def default_links
      consul_default_links.insert(
        consul_default_links.index { |link| link.is_a?(Array) && link[3]&.dig(:class) == "proposals-link" }.to_i + 1,
        proposal_templates_link
      ).compact
    end

    def proposal_templates_link
      return unless feature?(:proposals)

      [
        t("custom.admin.menu.proposal_templates"),
        admin_proposal_templates_path,
        controller_name == "proposal_templates",
        class: "proposal-templates-link"
      ]
    end
end
