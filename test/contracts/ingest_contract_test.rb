require "test_helper"

# Los mismos fixtures que recorren los tests de Python (pipeline/tests/shared):
# los dos lados deben llegar al mismo resultado.
class IngestContractTest < ActiveSupport::TestCase
  FIXTURES = Rails.root.join("contracts/fixtures/ingest")
  VALID = FIXTURES.glob("valid/*.json").sort
  INVALID = FIXTURES.glob("invalid/*.json").sort

  test "there are fixtures on both sides" do
    assert_not_empty VALID
    assert_not_empty INVALID
  end

  VALID.each do |path|
    test "valid fixture #{path.basename} passes" do
      assert_matches_contract :ingest, JSON.parse(path.read)
    end
  end

  # Los fixtures inválidos se llaman <campo>--<motivo>.json.
  INVALID.each do |path|
    test "invalid fixture #{path.basename} names its field" do
      assert_equal [ path.basename.to_s.split("--").first ], contract_failures(:ingest, JSON.parse(path.read))
    end
  end

  test "accepts symbol keys, as Rails builds payloads" do
    assert_matches_contract :ingest, { schema_version: 1, organization_id: 1, import_batch_id: 2, file_key: "abc" }
  end

  test "reports every missing field" do
    assert_equal %w[file_key import_batch_id organization_id], contract_failures(:ingest, { schema_version: 1 })
  end

  test "a payload that is not an object fails as a whole" do
    assert_equal [ "(payload)" ], contract_failures(:ingest, [ 1, 2 ])
  end
end
