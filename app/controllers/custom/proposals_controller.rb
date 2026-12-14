load Rails.root.join("app", "controllers", "proposals_controller.rb")

class ProposalsController
  skip_load_and_authorize_resource only: :select_template
  skip_authorization_check only: :select_template
  skip_before_action :authenticate_user!, only: [:index, :show, :map, :summary, :select_template]

  def select_template
    @proposal_templates = Proposal.active_templates.includes(:image).order(created_at: :desc)
  end

  alias_method :consul_new, :new

  def new
    if params[:template_id].present?
      template = Proposal.active_templates.find_by(id: params[:template_id])
      if template
        if PrerequisiteChecks.for_template(template)
          check_data = PrerequisiteChecks.verify_token(params[:check_token], template)
          return redirect_to proposal_template_check_path(template) unless check_data
        end

        @resource = @proposal || Proposal.new
        template.translations.each do |translation|
          @resource.translations.build(
            locale: translation.locale,
            title: translation.title,
            summary: translation.summary,
            description: translation.description
          )
        end
        @resource.tag_list = template.public_tag_list
        if check_data && check_data["latitude"] && check_data["longitude"]
          @resource.build_map_location(latitude: check_data["latitude"],
                                       longitude: check_data["longitude"],
                                       zoom: check_data["zoom"] || Setting["map.zoom"])
        end
        @proposal = @resource
        set_resource_instance
        return render :new
      end
    end

    consul_new
  end

  private

    alias_method :consul_index_customization, :index_customization

    def index_customization
      consul_index_customization
      @resources = @resources.not_templates
    end
end
