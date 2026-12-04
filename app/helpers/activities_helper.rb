module ActivitiesHelper
  # The public link to a shareable activity, or nil while it isn't shareable.
  def share_url_for(activity)
    shared_activity_url(activity.signed_id(purpose: :share)) if activity.shareable_link?
  end
end
