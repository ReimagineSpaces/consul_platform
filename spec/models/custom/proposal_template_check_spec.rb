require "rails_helper"

describe Proposal do
  describe "#prerequisite_check_key" do
    let(:template) { create(:proposal, tag_list: "proposal_template, Grün") }

    it "is stored as an internal tag that is not public" do
      template.update!(prerequisite_check_key: "mikro_wald")

      expect(template.reload.prerequisite_check_key).to eq "mikro_wald"
      expect(template.tag_list).to include "check:mikro_wald"
      expect(template.public_tag_list).to eq ["Grün"]
    end

    it "finds the check when an existing tag has a different case" do
      create(:proposal, tag_list: "check:Mikro_Wald")

      template.update!(prerequisite_check_key: "mikro_wald")

      expect(template.reload.tag_list).to include "check:Mikro_Wald"
      expect(template.prerequisite_check_key).to eq "mikro_wald"
      expect(PrerequisiteChecks.for_template(template).key).to eq "mikro_wald"
    end

    it "is kept when the public tags change" do
      template.update!(prerequisite_check_key: "mikro_wald")

      template.update!(tag_list: "Wald", prerequisite_check_key: "mikro_wald")

      expect(template.reload.tag_list).to contain_exactly("Wald", "check:mikro_wald")
    end

    it "ignores check tags typed into the tag list" do
      template.update!(tag_list: "Wald, check:mikro_wald", prerequisite_check_key: "")

      expect(template.reload.prerequisite_check_key).to be nil
    end

    it "removes the check when set to blank" do
      template.update!(prerequisite_check_key: "mikro_wald")
      template.update!(prerequisite_check_key: "")

      expect(template.reload.tag_list).not_to include "check:mikro_wald"
    end

    it "rejects checks that are not defined" do
      template.prerequisite_check_key = "Abpflastern"

      expect(template).not_to be_valid
      expect(template.errors[:prerequisite_check_key]).to be_present
    end

    it "does not touch the tags unless it is assigned" do
      template.update!(tag_list: "Grün, check:mikro_wald")

      expect(template.reload.prerequisite_check_key).to eq "mikro_wald"
    end
  end
end
