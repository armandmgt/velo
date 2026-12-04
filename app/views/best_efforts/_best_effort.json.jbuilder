json.extract! best_effort, :id, :activity_id, :distance, :elapsed_seconds, :average_power, :rank, :start_index, :end_index
json.removed_at best_effort.removed_at&.iso8601
