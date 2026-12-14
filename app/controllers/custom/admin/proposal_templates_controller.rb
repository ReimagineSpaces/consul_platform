class Admin::ProposalTemplatesController < Admin::BaseController
  include Translatable
  include ImageAttributes

  before_action :load_template, only: [:edit, :update, :destroy, :toggle_active]

  def index
    @proposal_templates = Proposal.templates
                                  .includes(:image)
                                  .order(created_at: :desc)
                                  .page(params[:page])
  end

  def new
    @proposal_template = Proposal.new
  end

  def create
    @proposal_template = Proposal.new(template_params)
    @proposal_template.author = current_user
    @proposal_template.tag_list.add(Proposal::TEMPLATE_TAG_NAME)
    @proposal_template.published_at = Time.current
    @proposal_template.terms_of_service = "1"

    if @proposal_template.save
      redirect_to admin_proposal_templates_path, notice: t("custom.admin.proposal_templates.create.notice")
    else
      render :new
    end
  end

  def edit
  end

  def update
    if @proposal_template.update(template_params)
      # Ensure the template tag is not accidentally removed
      unless @proposal_template.tag_list.include?(Proposal::TEMPLATE_TAG_NAME)
        @proposal_template.tag_list.add(Proposal::TEMPLATE_TAG_NAME)
        @proposal_template.save
      end
      redirect_to admin_proposal_templates_path, notice: t("custom.admin.proposal_templates.update.notice")
    else
      render :edit
    end
  end

  def destroy
    @proposal_template.destroy!
    redirect_to admin_proposal_templates_path, notice: t("custom.admin.proposal_templates.destroy.notice")
  end

  def toggle_active
    @proposal_template.toggle_template_active!
    redirect_to admin_proposal_templates_path, notice: t("custom.admin.proposal_templates.toggle_active.notice")
  end

  private

    def load_template
      @proposal_template = Proposal.templates.find(params[:id])
    end

    def template_params
      params.require(:proposal).permit(allowed_params)
    end

    def allowed_params
      attributes = [:tag_list, :responsible_name, :prerequisite_check_key,
                     image_attributes: image_attributes]
      translations_attributes = translation_params(Proposal, only: [:title, :description, :summary])
      [*attributes, translations_attributes]
    end
end
