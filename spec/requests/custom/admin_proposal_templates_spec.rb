require "rails_helper"

describe "Admin proposal templates" do
  before { sign_in(create(:administrator).user) }

  let(:template_params) do
    {
      translations_attributes: { "0" => { locale: "en",
                                          title: "Mikro-Wald",
                                          summary: "Plant a tiny forest",
                                          description: "Description" }},
      tag_list: "Grün",
      responsible_name: "Admin Person",
      prerequisite_check_key: "mikro_wald"
    }
  end

  it "creates a template with a prerequisite check" do
    post admin_proposal_templates_path, params: { proposal: template_params }

    template = Proposal.templates.last
    expect(response).to redirect_to admin_proposal_templates_path
    expect(template.prerequisite_check_key).to eq "mikro_wald"
    expect(PrerequisiteChecks.for_template(template).key).to eq "mikro_wald"
  end

  it "keeps the check when editing and shows it selected" do
    template = create(:proposal, tag_list: "proposal_template, check:mikro_wald")

    get edit_admin_proposal_template_path(template)
    expect(response.body).to match(/<option selected="selected" value="mikro_wald">/)

    patch admin_proposal_template_path(template),
          params: { proposal: { tag_list: "Wald", prerequisite_check_key: "mikro_wald" }}

    expect(template.reload.tag_list).to contain_exactly("Wald", "check:mikro_wald", "proposal_template")
  end

  it "shows the check in the list" do
    create(:proposal, tag_list: "proposal_template, check:mikro_wald")
    create(:proposal, tag_list: "proposal_template, check:Gone")

    get admin_proposal_templates_path

    expect(response.body).to include I18n.t("custom.prerequisite_checks.checks.mikro_wald")
    expect(response.body).to include "Unknown check &quot;gone&quot;"
  end

  it "shows how many templates there are" do
    create_list(:proposal, 3, tag_list: "proposal_template")

    get admin_proposal_templates_path

    expect(response.body).to include "<h3>There are 3 proposals</h3>"
  end
end
