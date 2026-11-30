# The downsampled, aligned series of an activity for the native charts (ADR 0008).
# JSON only: the web page reads its charts from the show page.
class Activities::StreamsController < ApplicationController
  def show
    activity = Current.user.activities.find(params[:activity_id])

    respond_to do |format|
      format.json do
        render json: ActivityStreams.new(activity).to_h if stale?(activity)
      end
    end
  end
end
