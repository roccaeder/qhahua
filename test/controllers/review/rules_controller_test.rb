require "test_helper"

class Review::RulesControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @organization = identity_organizations(:acme)
    Current.set(organization: @organization) do
      @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "reglas==")
      @family = Catalog::Category.create!(name: "Hogar").subcategories.create!(name: "Cajas")
        .product_families.create!(name: "Almacenamiento", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
  end

  test "the group page offers to save a rule, prefilled with the group name" do
    item("CAJA ALMACENAMIENTO")
    sign_in_as users(:one)

    get review_group_path("acme", name: "caja almacenamiento")

    assert_select "#rule-form form[action='#{new_review_rule_path("acme")}'][method='get']" do
      assert_select "input[name='keywords'][value='caja almacenamiento']"
      assert_select "select[name='family_id']"
    end
  end

  test "shows the impact before saving" do
    item("CAJA ALMACENAMIENTO, 30L", fob: 100)
    item("CAJA ALMACENAMIENTO, 12L", fob: 50)
    sign_in_as users(:one)

    get new_review_rule_path("acme", keywords: "caja almacenamiento", family_id: @family.id, group: "caja almacenamiento")

    assert_response :success
    assert_select "#rule-impact p:first-child",
      I18n.t("review.rules.new.impact", count: 2, rows: "2", fob: Money.usd(150).to_s)
    assert_select "form[action='#{review_rules_path("acme")}'] input[name='keywords'][value='caja almacenamiento']"
  end

  test "without keywords or family goes back" do
    sign_in_as users(:one)

    get new_review_rule_path("acme", keywords: " ", family_id: @family.id)

    assert_redirected_to review_groups_path("acme")
    assert_equal I18n.t("review.rules.new.incomplete"), flash[:alert]
  end

  test "confirming saves the rule, reclassifies and returns to the group" do
    item("CAJA ALMACENAMIENTO")
    sign_in_as users(:one)

    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      post review_rules_path("acme"), params: { keywords: "caja almacenamiento", family_id: @family.id, group: "caja almacenamiento" }
    end

    assert_redirected_to review_group_path("acme", name: "caja almacenamiento")
    assert_equal I18n.t("review.rules.create.added"), flash[:notice]
    assert Current.set(organization: @organization) { Catalog::ClassificationRule.exists?(match_key: "caja almacenamiento") }
  end

  test "a generic word alone is blocked with its reason" do
    sign_in_as users(:one)

    post review_rules_path("acme"), params: { keywords: "CAJA", family_id: @family.id, group: "caja" }

    assert_redirected_to new_review_rule_path("acme", keywords: "CAJA", family_id: @family.id, group: "caja")
    assert_match "«caja»", flash[:alert]
    assert_not Current.set(organization: @organization) { Catalog::ClassificationRule.exists? }
  end

  test "an analyst cannot save rules" do
    item("CAJA ALMACENAMIENTO")
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "analyst")
    sign_in_as users(:two)

    get review_group_path("acme", name: "caja almacenamiento")
    assert_select "#rule-form", count: 0

    get new_review_rule_path("acme", keywords: "caja almacenamiento", family_id: @family.id)
    assert_response :forbidden

    post review_rules_path("acme"), params: { keywords: "caja almacenamiento", family_id: @family.id }
    assert_response :forbidden
  end

  private
    def item(description, fob: 10)
      Current.set(organization: @organization) do
        Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7,
          description_group: "caja almacenamiento", commercial_description: description, fob_usd: fob,
          classification_method: "group", review_reason: "unclassified")
      end
    end
end
