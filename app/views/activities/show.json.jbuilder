# Activity detail for the native screen (docs/native-json-api.md). The series
# behind the charts are on /activities/:id/streams.json. Owner only, so the track
# is never trimmed by map privacy.
user = @activity.user
located_elapsed = @activity.located_elapsed_seconds
elapsed_at = ->(index) { located_elapsed[index] if index }

json.partial! "activities/activity_headline", activity: @activity
json.description @activity.description
json.visibility @activity.visibility
json.map_hidden @activity.map_hidden
json.share_url(@activity.shareable_link? ? shared_activity_url(@activity.signed_id(purpose: :share)) : nil)

json.gear do
  if @activity.gear
    json.id @activity.gear.id
    json.name @activity.gear.name
    json.kind @activity.gear.kind
  else
    json.nil!
  end
end

json.effort_score do
  if @activity.effort_score
    json.value @activity.effort_score.to_f
    json.band @activity.effort_band
    json.source @activity.effort_score_source
  else
    json.nil!
  end
end

json.heart_rate_zones do
  zones = @activity.heart_rate_zone_distribution(user.max_heart_rate)
  if zones
    json.array! zones do |zone|
      json.zone zone[:index] + 1
      json.min_bpm zone[:min_bpm]
      json.max_bpm zone[:max_bpm]
      json.seconds zone[:seconds]
      json.percent zone[:percent]
    end
  else
    json.nil!
  end
end

json.power_zones do
  zones = @activity.power_zone_distribution(user.ftp)
  if zones
    json.array! zones do |zone|
      json.zone zone[:index] + 1
      json.min_watts zone[:min_watts]
      json.max_watts zone[:max_watts]
      json.seconds zone[:seconds]
      json.percent zone[:percent]
    end
  else
    json.nil!
  end
end

json.best_efforts @activity.best_efforts.sort_by { |effort| [ effort.power? ? 1 : 0, effort.power? ? effort.elapsed_seconds : effort.meters ] } do |effort|
  json.id effort.id
  json.key effort.distance
  json.kind effort.power? ? "power" : "distance"
  json.meters effort.power? ? nil : effort.meters
  json.elapsed_seconds effort.elapsed_seconds
  json.average_power effort.average_power
  json.rank effort.rank
  json.removed effort.removed?
  json.start_s elapsed_at.(effort.start_index)
  json.end_s elapsed_at.(effort.end_index)
end

json.segment_efforts @activity.segment_efforts.includes(:segment).sort_by(&:start_index) do |effort|
  json.id effort.id
  json.segment_id effort.segment_id
  json.name effort.segment.name
  json.elapsed_seconds effort.elapsed_seconds
  json.rank effort.rank
  json.private effort.private
  json.start_s elapsed_at.(effort.start_index)
  json.end_s elapsed_at.(effort.end_index)
end

json.track(@activity.path ? JSON.parse(@activity.simplified_track_geojson) : nil)
