# The native tab badge: what the web bell counts, as JSON.
class NotificationsController < ApplicationController
  def show
    respond_to do |format|
      format.json do
        counts = Current.user.notification_counts
        render json: counts if stale?(etag: counts)
      end
    end
  end
end
