require "test_helper"

class Catalog::ListQueryTest < ActiveSupport::TestCase
  setup do
    Current.organization = identity_organizations(:acme)
    %w[jarras Árboles termos Botellas].each { |name| Catalog::Category.create!(name: name) }
  end

  test "pages by cursor, ordered by name, without repeating rows" do
    query = Catalog::ListQuery.new(Catalog::Category.all, page_size: 3)

    first = query.call
    second = query.call(after: first.next_cursor)

    assert_equal 3, first.records.size
    assert_nil second.next_cursor
    assert_equal [ 4, 4 ], [ first.total, second.total ]
    assert_equal Catalog::Category.order(Arel.sql("lower(name)")).pluck(:name), (first.records + second.records).map(&:name)
  end

  test "rows with the same name are not skipped between pages" do
    categories = Catalog::Category.order(:id).first(3)
    categories.each { |category| category.subcategories.create!(name: "Acero") }
    query = Catalog::ListQuery.new(Catalog::Subcategory.all, page_size: 2)

    first = query.call

    assert_equal 3, (first.records + query.call(after: first.next_cursor).records).uniq.size
  end

  test "searches ignoring case and accents, and treats % literally" do
    query = Catalog::ListQuery.new(Catalog::Category.all)

    assert_equal [ "Árboles" ], query.call(search: "arbol").records.map(&:name)
    assert_empty query.call(search: "%").records
  end

  test "the total counts only what matches the search" do
    query = Catalog::ListQuery.new(Catalog::Category.all)

    assert_equal 1, query.call(search: "arbol").total
    assert_equal 0, query.call(search: "%").total
  end

  test "never uses OFFSET" do
    queries = []
    subscriber = ->(*, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      Catalog::ListQuery.new(Catalog::Category.all, page_size: 1).call(after: Catalog::Category.first.id)
    end

    assert_no_match(/OFFSET/i, queries.join)
  end
end
