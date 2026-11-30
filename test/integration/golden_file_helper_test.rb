require "test_helper"

class GoldenFileHelperTest < ActionDispatch::IntegrationTest
  golden_clock

  setup { @dir = Pathname.new(Dir.mktmpdir) }
  teardown { FileUtils.rm_rf(@dir) }

  def golden_dir = @dir

  test "golden_clock pins now" do
    assert_equal GoldenFileHelper::GOLDEN_NOW, Time.current
  end

  test "passes when the response matches the file" do
    @dir.join("sample.json").write(%({\n  "a": 1\n}\n))
    assert_golden "sample", { "a" => 1 }
  end

  test "fails on a difference or a missing file" do
    @dir.join("sample.json").write(%({\n  "a": 1\n}\n))
    assert_raises(Minitest::Assertion) { assert_golden "sample", { "a" => 2 } }
    assert_raises(Minitest::Assertion) { assert_golden "absent", { "a" => 1 } }
  end

  test "UPDATE_GOLDEN rewrites the file" do
    ENV["UPDATE_GOLDEN"] = "1"
    assert_golden "nested/sample", { "a" => 2 }
    assert_equal %({\n  "a": 2\n}\n), @dir.join("nested/sample.json").read
  ensure
    ENV.delete("UPDATE_GOLDEN")
  end
end
