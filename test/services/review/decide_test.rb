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

  test "out of market is remembered with the decision and in the history" do
    item("ALINEADOR DENTAL")

    decide(family_id: @family.id, out_of_market: true)

    Current.set(organization: @organization) do
      assert Review::DescriptionDecision.sole.out_of_market
      assert Review::ReviewDecision.sole.out_of_market
    end
  end

  test "a new family is created and the group assigned to it" do
    item("ALINEADOR DENTAL")

    result = Review.decide_new_family(organization: @organization, user: users(:one), group: "alineador",
      parent_id: @family.subcategory_id, name: "Brackets", unit_id: @family.unit_id)

    assert result.success?
    labels = Catalog.family_labels(@organization).value
    assert_equal "Salud › Ortodoncia › Brackets", labels[result.value.product_family_id]
    assert_equal 1, @events.size
  end

  test "without the family nothing is decided, and without the group no family is created" do
    item("ALINEADOR DENTAL")

    invalid = Review.decide_new_family(organization: @organization, user: users(:one), group: "alineador",
      parent_id: @family.subcategory_id, name: "Alineadores", unit_id: @family.unit_id)
    missing = Review.decide_new_family(organization: @organization, user: users(:one), group: "no existe",
      parent_id: @family.subcategory_id, name: "Brackets", unit_id: @family.unit_id)

    assert_equal [ :invalid_family, :group_not_found ], [ invalid.error, missing.error ]
    assert_equal 1, Catalog.family_labels(@organization).value.size
    assert_equal 0, Current.set(organization: @organization) { Review::ReviewDecision.count }
    assert_empty @events
  end

  test "splitting a group assigns only the chosen descriptions and leaves the rest pending" do
    item("ALINEADOR DENTAL, KIT")
    item("ALINEADOR DENTAL, KIT")
    item("ALINEADOR DE ZAPATOS")

    result = decide(family_id: @family.id, descriptions: [ "ALINEADOR DENTAL, KIT" ])

    assert_equal [ 1, 2 ], [ result.value.descriptions_count, result.value.rows_count ]
    Current.set(organization: @organization) do
      assert_equal [ "ALINEADOR DENTAL, KIT" ], Review::DescriptionDecision.pluck(:description)
      assert_equal [ "ALINEADOR DE ZAPATOS" ], Review::PendingGroupsQuery.new.descriptions("alineador")
    end
  end

  test "a split without descriptions or with ones from another group is rejected" do
    item("ALINEADOR DENTAL")

    assert_equal :unknown_descriptions, decide(family_id: @family.id, descriptions: []).error
    assert_equal :unknown_descriptions, decide(family_id: @family.id, descriptions: [ "OTRA COSA" ]).error
    assert_equal 0, Current.set(organization: @organization) { Review::DescriptionDecision.count }
    assert_empty @events
  end

  test "merging groups assigns all of them, one decision each, announced once" do
    item("ALINEADOR DENTAL")
    item("BRACKET METALICO", group: "bracket")
    item("BRACKET CERAMICO", group: "bracket")

    result = merge(groups: [ "alineador", "bracket" ])

    assert_equal [ [ "alineador", 1 ], [ "bracket", 2 ] ], result.value.map { [ it.description_group, it.rows_count ] }
    assert_equal 0, Review.pending_groups_count(organization: @organization).value
    assert_equal 1, @events.size
  end

  test "merging needs two groups and a known family, and is all or nothing" do
    item("ALINEADOR DENTAL")

    assert_equal :too_few_groups, merge(groups: [ "alineador", "alineador" ]).error
    assert_equal :unknown_family, merge(groups: [ "alineador", "bracket" ], family_id: "abc").error
    assert_equal :group_not_found, merge(groups: [ "alineador", "no existe" ]).error
    assert_equal 0, Current.set(organization: @organization) { Review::DescriptionDecision.count + Review::ReviewDecision.count }
    assert_empty @events
  end

  test "reverting forgets its descriptions, keeps the history and announces it" do
    item("ALINEADOR DENTAL")
    reverted = []
    subscriber = EventBus.subscribe(Review::RevertDecision::EVENT) { |payload| reverted << payload }
    decision = decide(family_id: @family.id, out_of_market: true).value

    result = revert(decision)

    assert result.success?
    Current.set(organization: @organization) do
      assert_equal 0, Review::DescriptionDecision.count
      assert_equal [ "ALINEADOR DENTAL" ], Review::PendingGroupsQuery.new.descriptions("alineador")
      assert_equal users(:two), decision.reload.reverted_by
      assert decision.reverted?
    end
    assert_equal [ { organization_id: @organization.id, review_decision_id: decision.id } ], reverted
  ensure
    EventBus.unsubscribe(subscriber)
  end

  test "reverting then deciding again leaves the memory as it was" do
    item("ALINEADOR DENTAL, KIT")
    item("ALINEADOR DE ZAPATOS")
    memory = -> { Current.set(organization: @organization) { Review::DescriptionDecision.pluck(:description, :product_family_id, :out_of_market).sort } }
    first = decide(family_id: @family.id, descriptions: [ "ALINEADOR DENTAL, KIT" ]).value
    before = memory.call

    revert(first)
    decide(family_id: @family.id, descriptions: [ "ALINEADOR DENTAL, KIT" ])

    assert_equal before, memory.call
  end

  test "reverting one merged group leaves the other decided" do
    item("ALINEADOR DENTAL")
    item("BRACKET METALICO", group: "bracket")
    alineador, _bracket = merge(groups: [ "alineador", "bracket" ]).value

    revert(alineador)

    assert_equal 1, Review.pending_groups_count(organization: @organization).value
    assert_equal [ "BRACKET METALICO" ], Current.set(organization: @organization) { Review::DescriptionDecision.pluck(:description) }
  end

  test "a decision is reverted once, and one without remembered descriptions cannot be" do
    item("ALINEADOR DENTAL")
    decision = decide(family_id: @family.id).value
    revert(decision)
    legacy = Current.set(organization: @organization) do
      Review::ReviewDecision.create!(user: users(:one), description_group: "viejo", product_family_id: @family.id,
        descriptions_count: 1, rows_count: 1)
    end

    assert_equal :already_reverted, revert(decision).error
    assert_equal :not_revertible, revert(legacy).error
  end

  test "dismissing remembers the descriptions without family and leaves the queue" do
    item("ALINEADOR DENTAL")
    item("ALINEADOR DE ZAPATOS")

    result = Review.dismiss(organization: @organization, user: users(:one), group: "alineador",
      descriptions: [ "ALINEADOR DE ZAPATOS" ])

    assert result.value.dismissed?
    Current.set(organization: @organization) do
      assert_equal [ [ "ALINEADOR DE ZAPATOS", nil ] ], Review::DescriptionDecision.pluck(:description, :product_family_id)
      assert_equal [ "ALINEADOR DENTAL" ], Review::PendingGroupsQuery.new.descriptions("alineador")
    end
    assert_equal 1, @events.size
  end

  test "reverting a dismissal brings the group back to the queue" do
    item("ALINEADOR DENTAL")
    decision = Review.dismiss(organization: @organization, user: users(:one), group: "alineador").value

    revert(decision)

    assert_equal 1, Review.pending_groups_count(organization: @organization).value
  end

  test "a missing group cannot be dismissed" do
    assert_equal :group_not_found, Review.dismiss(organization: @organization, user: users(:one), group: "no existe").error
    assert_empty @events
  end

  test "counts the pending groups of the given organization, before and after deciding" do
    item("ALINEADOR DENTAL")

    assert_equal 1, Review.pending_groups_count(organization: @organization).value
    assert_equal 0, Review.pending_groups_count(organization: identity_organizations(:globex)).value

    decide(family_id: @family.id)

    assert_equal 0, Review.pending_groups_count(organization: @organization).value
  end

  private
    def decide(family_id:, out_of_market: false, descriptions: nil)
      Review.decide(organization: @organization, user: users(:one), group: "alineador", family_id:, descriptions:, out_of_market:)
    end

    def revert(decision)
      Review.revert(organization: @organization, user: users(:two), decision: decision)
    end

    def merge(groups:, family_id: @family.id)
      Review.merge_groups(organization: @organization, user: users(:one), groups:, family_id:)
    end

    def item(description, group: "alineador")
      Current.set(organization: @organization) do
        Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7,
          description_group: group, commercial_description: description, fob_usd: 10,
          classification_method: "group", review_reason: "unclassified")
      end
    end
end
