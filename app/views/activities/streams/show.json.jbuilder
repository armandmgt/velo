# The downsampled, aligned series of an activity (docs/native-json-api.md).
json.extract! @streams, :elapsed_s, :distance, :coordinate, :altitude, :speed, :cadence, :power, :heart_rate
