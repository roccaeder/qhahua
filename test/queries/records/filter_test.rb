require "test_helper"

class Records::FilterTest < ActiveSupport::TestCase
  FULL = { "family_id" => "3", "from" => "2026-01-01", "to" => "2026-03-31",
           "supplier" => "PROVEEDOR ANDINO", "country" => "CHINA", "tariff_code" => "3924109000" }.freeze

  test "an empty filter is valid and shows everything" do
    filter = Records::Filter.from_params({})

    assert filter.valid?
    assert filter.empty?
    assert_equal({}, filter.to_params)
  end

  test "goes to the URL and back without losing anything" do
    filter = Records::Filter.from_params(FULL)

    assert filter.valid?
    assert_equal FULL, filter.to_params
    assert_equal filter, Records::Filter.from_params(filter.to_params)
  end

  test "keeps only its own keys, trims spaces and drops blanks" do
    params = ActionController::Parameters.new(country: "  PERU ", supplier: "", page: "2", slug: "acme")

    assert_equal({ "country" => "PERU" }, Records::Filter.from_params(params.permit!).to_params)
  end

  test "reads the dates" do
    filter = Records::Filter.from_params(FULL)

    assert_equal [ Date.new(2026, 1, 1), Date.new(2026, 3, 31) ], [ filter.from_date, filter.to_date ]
  end

  test "a date that does not exist is an error" do
    filter = Records::Filter.from_params("from" => "2026-02-31", "to" => "9 de enero")

    assert_not filter.valid?
    assert_equal [ "no es una fecha" ], filter.errors[:from]
    assert_equal [ "no es una fecha" ], filter.errors[:to]
  end

  test "from after to is an error" do
    filter = Records::Filter.from_params("from" => "2026-03-01", "to" => "2026-01-01")

    assert_not filter.valid?
    assert_equal [ "debe ser igual o posterior a «Desde»" ], filter.errors[:to]
  end

  test "the tariff code has 10 digits and the family is an id" do
    filter = Records::Filter.from_params("tariff_code" => "3924.10", "family_id" => "termos")

    assert_not filter.valid?
    assert_equal [ "debe tener 10 dígitos" ], filter.errors[:tariff_code]
    assert_equal [ "no es una subcategoría válida" ], filter.errors[:family_id]
  end

  test "the classification is classified, unclassified or none" do
    assert Records::Filter.from_params("classification" => "unclassified").valid?
    assert_not Records::Filter.from_params("classification" => "todas").valid?
  end

  test "validating never queries the database" do
    queries = []
    subscriber = ->(*, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      Records::Filter.from_params("from" => "x", "family_id" => "999").valid?
    end

    assert_empty queries
  end
end
