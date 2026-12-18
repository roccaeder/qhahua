require "test_helper"

class Catalog::AddRuleTest < ActiveSupport::TestCase
  setup do
    @acme = identity_organizations(:acme)
    @family = Current.set(organization: @acme) do
      Catalog::Category.create!(name: "Hogar").subcategories.create!(name: "Cajas")
        .product_families.create!(name: "Almacenamiento", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
    @events = []
    @subscriber = EventBus.subscribe(Catalog::RULE_ADDED) { |payload| @events << payload }
  end

  teardown { EventBus.unsubscribe(@subscriber) }

  test "saves the rule and announces it" do
    result = Catalog.add_rule(organization: @acme, family_id: @family.id, keywords: "Caja almacenamiento")

    assert result.success?
    Current.set(organization: @acme) do
      assert_equal [ "caja almacenamiento", @family ], Catalog::ClassificationRule.find(result.value).then { [ it.match_key, it.product_family ] }
    end
    assert_equal [ { organization_id: @acme.id, rule_id: result.value } ], @events
  end

  test "a generic word alone or a foreign family is explained and not announced" do
    foreign = Current.set(organization: identity_organizations(:globex)) do
      Catalog::Category.create!(name: "Ajena").subcategories.create!(name: "Ajena")
        .product_families.create!(name: "Ajena", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end

    generic = Catalog.add_rule(organization: @acme, family_id: @family.id, keywords: "CAJA")
    other = Catalog.add_rule(organization: @acme, family_id: foreign.id, keywords: "caja ajena")

    assert_equal [ :invalid_rule, :invalid_rule ], [ generic.error, other.error ]
    assert_match "«caja»", generic.details[:messages].to_sentence
    assert_empty @events
  end
end
