class BestEffortsController < ApplicationController
  before_action :set_best_effort

  # Retirer / Rétablir. A best effort is computed at ingest; `removed` is the
  # only thing its owner changes (ADR 0009).
  def update
    @best_effort.update!(params.expect(best_effort: [ :removed ]))

    respond_to do |format|
      format.html { redirect_back_or_to activity_path(@best_effort.activity_id), status: :see_other }
      format.json
    end
  end

  private

  def set_best_effort
    @best_effort = BestEffort.joins(:activity).where(activities: { user_id: Current.user.id })
      .find(params[:id])
  end
end
