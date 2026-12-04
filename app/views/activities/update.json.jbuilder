# Every field a PATCH can change, whichever were sent: a sport change can also
# drop the gear, and naming clears `name_pending` (ADR 0009).
json.extract! @activity, :id, :name, :description, :sport, :visibility, :map_hidden, :gear_id, :name_pending
json.share_url share_url_for(@activity)
