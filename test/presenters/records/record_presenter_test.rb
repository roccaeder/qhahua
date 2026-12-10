require "test_helper"

class Records::RecordPresenterTest < ActiveSupport::TestCase
  LABELS = { 3 => "Menaje › Termos › Termo" }.freeze

  test "formats money with its currency, rounding half up and without Float" do
    row = present(fob_usd: BigDecimal("1234.575"), cif_usd: BigDecimal("1300.5"))

    assert_equal "US$ 1.234,58", row.fob
    assert_equal "US$ 1.300,50", row.cif
  end

  test "shows the date short and the quantity with its unit" do
    row = present(declared_on: Date.new(2026, 1, 9), quantity_1: BigDecimal("1200.500000"), unit_1: "u")

    assert_equal "09-ene-2026", row.declared_on
    assert_equal "1.200,5 u", row.quantity
  end

  test "names the family, or says it is not classified" do
    assert_equal "Menaje › Termos › Termo", present(product_family_id: 3).family
    assert_equal I18n.t("records.unclassified"), present(product_family_id: nil).family
  end

  test "a missing value shows a dash" do
    row = present

    assert_equal [ "–", "–", "–", "–" ], [ row.declared_on, row.fob, row.cif, row.quantity ]
  end

  private
    def present(**attributes)
      Records::RecordPresenter.new(Records::Record.unscoped.new(attributes), family_labels: LABELS)
    end
end
