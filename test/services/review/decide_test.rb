require "test_helper"

class Review::DecideTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    Current.set(organization: @organization) do
      @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "decidir==")
      @family = Catalog::Category.create!(name: "Salud").subcategories.create!(name: "Ortodoncia")
        .product_families.create!(name: "Alineadores", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
    @events = []
    @subscriber = EventBus.subscribe("review.decided") { |payload| @events << payload }
  end

  teardown { EventBus.unsubscribe(@subscriber) }

  test "remembers every description of the group, keeps the history and announces it" do
    item("ALINEADOR DENTAL, KIT")
    item("ALINEADOR DENTAL, KIT")
    item("ALINEADOR DENTAL, REFUERZO")

    result = decide(family_id: @family.id.to_s)

    assert result.success?
    Current.set(organization: @organization) do
      memory = Review::DescriptionDecision.order(:description)
      assert_equal [ "ALINEADOR DENTAL, KIT", "ALINEADOR DENTAL, REFUERZO" ], memory.map(&:description)
      assert_equal [ @family.id ], memory.map(&:product_family_id).uniq
      assert_equal [ users(:one) ], memory.map(&:decided_by).uniq
    end
    decision = result.value
    assert_equal [ "alineador", @family.id, 2, 3 ],
      [ decision.description_group, decision.product_family_id, decision.descriptions_count, decision.rows_count ]
    assert_equal [ { organization_id: @organization.id, review_decision_id: decision.id } ], @events
  end

  test "a family of another organization is rejected" do
    item("ALINEADOR DENTAL")
    foreign = Current.set(organization: identity_organizations(:globex)) do
      Catalog::Category.create!(name: "Ajena").subcategories.create!(name: "Ajena")
        .product_families.create!(name: "Ajena", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end

    assert_equal :unknown_family, decide(family_id: foreign.id).error
    assert_equal :unknown_family, decide(family_id: "abc").error
    assert_empty @events
  end

  test "a group without pending rows cannot be decided" do
    assert_equal :group_not_found, decide(family_id: @family.id).error
    assert_empty @events
  end

  test "deciding the same group twice does not duplicate the memory" do
    item("ALINEADOR DENTAL")
    decide(family_id: @family.id)

    assert_equal :group_not_found, decide(family_id: @family.id).error
    assert_equal 1, Current.set(organization: @organization) { Review::DescriptionDecision.count }
  end

  test "counts the pending groups of the given organization, before and after deciding" do
    item("ALINEADOR DENTAL")

    assert_equal 1, Review.pending_groups_count(organization: @organization).value
    assert_equal 0, Review.pending_groups_count(organization: identity_organizations(:globex)).value

    decide(family_id: @family.id)

    assert_equal 0, Review.pending_groups_count(organization: @organization).value
  end

  private
    def decide(family_id:)
      Review.decide(organization: @organization, user: users(:one), group: "alineador", family_id: family_id)
    end

    def item(description)
      Current.set(organization: @organization) do
        Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7,
          description_group: "alineador", commercial_description: description, fob_usd: 10,
          classification_method: "group", review_reason: "unclassified")
      end
    end
end
