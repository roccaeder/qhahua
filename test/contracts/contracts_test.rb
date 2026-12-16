require "test_helper"

# Los mismos fixtures que recorren los tests de Python (pipeline/tests/shared):
# los dos lados deben llegar al mismo resultado.
class ContractsTest < ActiveSupport::TestCase
  # Un tipo de trabajo nuevo se agrega aquí y en pipeline/tests/shared/test_contracts.py.
  KINDS = %w[ingest reapply export].freeze
  FIXTURES = Rails.root.join("contracts/fixtures")

  KINDS.each do |kind|
    valid = FIXTURES.glob("#{kind}/valid/*.json").sort
    invalid = FIXTURES.glob("#{kind}/invalid/*.json").sort

    test "#{kind} has valid and invalid fixtures" do
      assert_not_empty valid
      assert_not_empty invalid
    end

    valid.each do |path|
      test "#{kind}: valid fixture #{path.basename} passes" do
        assert_matches_contract kind.to_sym, JSON.parse(path.read)
      end
    end

    # Los fixtures inválidos se llaman <campo>--<motivo>.json.
    invalid.each do |path|
      test "#{kind}: invalid fixture #{path.basename} names its field" do
        assert_equal [ path.basename.to_s.split("--").first ], contract_failures(kind.to_sym, JSON.parse(path.read))
      end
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

  test "Rails builds the export payload of the contract" do
    organization = identity_organizations(:acme)
    request = Current.set(organization: organization) { Exports::ExportRequest.new(id: 5) }

    assert_matches_contract :export, Exports::RequestExport.payload_for(request)
  end

  test "Rails builds the reapply payload of the contract" do
    assert_matches_contract :reapply, Ingestion::EnqueueReapply.payload_for(identity_organizations(:acme))
  end
end
