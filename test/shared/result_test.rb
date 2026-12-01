require "test_helper"

class ResultTest < ActiveSupport::TestCase
  test "ok is a success and exposes its value" do
    result = Result.ok(42)

    assert result.success?
    assert_not result.failure?
    assert_equal 42, result.value
    assert_nil result.error
    assert_empty result.details
  end

  test "ok without a value has a nil value" do
    assert_nil Result.ok.value
  end

  test "failure exposes the error code and details" do
    result = Result.failure(:duplicate_file, sha256: "abc")

    assert result.failure?
    assert_not result.success?
    assert_equal :duplicate_file, result.error
    assert_equal({ sha256: "abc" }, result.details)
  end

  test "reading the value of a failure raises instead of returning nil" do
    error = assert_raises(Result::NoValue) { Result.failure(:invalid).value }

    assert_includes error.message, ":invalid"
  end

  test "failure requires a Symbol as error code" do
    assert_raises(ArgumentError) { Result.failure("invalid") }
  end

  test "results are immutable" do
    details = { field: "email" }
    result = Result.failure(:invalid, details)

    assert result.frozen?
    assert result.details.frozen?
    details[:field] = "changed"
    assert_equal "email", result.details[:field], "changing the original hash must not change the result"
  end

  test "results can only be built with ok or failure" do
    assert_raises(NoMethodError) { Result.new(success: true) }
  end
end
