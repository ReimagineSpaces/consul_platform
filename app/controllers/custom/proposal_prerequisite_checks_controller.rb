class ProposalPrerequisiteChecksController < ApplicationController
  skip_authorization_check

  before_action :load_template
  before_action :load_definition

  def show
    @answers = {}
    @location = {}
  end

  def create
    @answers = params.fetch(:answers, {}).permit(*@definition.questions.map(&:id)).to_h
    @location = location_params
    state = @definition.questionnaire.evaluate(@answers)

    if state.blocked? || (state.complete? && location_ready?)
      @result = PrerequisiteChecks::Runner.new(@definition, answers: @answers, **@location).call
      @proposal_token = proposal_token if @result.allows_proposal?
      render :show
    else
      flash.now[:alert] = t("custom.prerequisite_checks.show.incomplete")
      render :show, status: :unprocessable_entity
    end
  end

  private

    def load_template
      @template = Proposal.active_templates.find(params[:proposal_template_id])
    end

    def load_definition
      @definition = PrerequisiteChecks.for_template(@template)
      redirect_to new_proposal_path(template_id: @template.id) unless @definition
    end

    def location_ready?
      !@definition.spatial? || @location.present?
    end

    def location_params
      latitude = Float(params[:latitude], exception: false)
      longitude = Float(params[:longitude], exception: false)
      return {} unless latitude&.between?(-90, 90) && longitude&.between?(-180, 180)

      zoom = Integer(params[:zoom], exception: false)
      { latitude: latitude, longitude: longitude, zoom: zoom }
    end

    def proposal_token
      PrerequisiteChecks.generate_token(@template, **@location)
    end
end
