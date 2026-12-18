require "rails_helper"

describe Proposal do
  describe ".not_templates" do
    let!(:proposals) { create_list(:proposal, 3) }
    let!(:template) { create(:proposal, tag_list: "proposal_template, Grün") }

    it "excludes templates on every page of a list" do
      pages = (1..2).map { |page| Proposal.order(:id).page(page).per(2).not_templates.to_a }

      expect(pages.flatten).to match_array proposals
    end

    it "excludes templates whatever the list is filtered by" do
      template.update!(selected: true)
      proposals.first.update!(selected: true)

      expect(Proposal.where(selected: true).not_templates).to eq [proposals.first]
    end

    it "excludes hidden templates" do
      template.hide

      expect(Proposal.with_hidden.not_templates).to match_array proposals
    end
  end
end
