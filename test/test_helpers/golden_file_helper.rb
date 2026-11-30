# Golden files: committed JSON responses in test/fixtures/api/<name>.json that
# the iOS and Android decoder tests read too, so renaming a field on Rails fails
# the native tests (docs/native-json-api.md).
#
#   assert_golden "activity_show"   # compares response.parsed_body
#
# `UPDATE_GOLDEN=1 bin/rails test …` rewrites the files instead of comparing;
# review the diff before committing. Output must be deterministic: fixture ids
# are stable, and `golden_clock` pins `now` for every test in the class.
module GoldenFileHelper
  # Fixed, with an offset, and outside DST so the Paris offset can't drift.
  GOLDEN_NOW = Time.utc(2026, 1, 15, 9, 30, 0)

  extend ActiveSupport::Concern

  class_methods do
    def golden_clock
      setup { travel_to GOLDEN_NOW }
    end
  end

  def golden_dir
    Rails.root.join("test/fixtures/api")
  end

  def assert_golden(name, actual = response.parsed_body)
    path = golden_dir.join("#{name}.json")
    rendered = "#{JSON.pretty_generate(actual)}\n"

    if ENV["UPDATE_GOLDEN"].present?
      FileUtils.mkdir_p(path.dirname)
      File.write(path, rendered)
      return pass
    end

    assert path.exist?, "Missing golden file #{path.relative_path_from(Rails.root)}. Run with UPDATE_GOLDEN=1 to create it."
    assert_equal File.read(path), rendered,
      "Response differs from #{path.relative_path_from(Rails.root)}. Run with UPDATE_GOLDEN=1 to accept the change."
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include GoldenFileHelper
end
