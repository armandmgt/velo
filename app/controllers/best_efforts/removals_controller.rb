class BestEfforts::RemovalsController < ApplicationController
  before_action :set_best_effort

  def create
    @best_effort.remove!
    respond_with_effort
  end

  def destroy
    @best_effort.restore!
    respond_with_effort
  end

  private

  def respond_with_effort
    respond_to do |format|
      format.html { redirect_back_or_to activity_path(@best_effort.activity_id), status: :see_other }
      format.json do
        render json: @best_effort.as_json(only: %i[ id activity_id distance elapsed_seconds average_power rank start_index end_index removed_at ])
      end
    end
  end

  def set_best_effort
    @best_effort = BestEffort.joins(:activity).where(activities: { user_id: Current.user.id })
      .find(params[:best_effort_id])
  end
end
