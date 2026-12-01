require "test_helper"

class OrganizationScopedTest < ActiveSupport::TestCase
  class ScopedThing < ApplicationRecord
    self.table_name = "scoped_things"
    include OrganizationScoped
  end

  # Modelo con organization_id pero sin el concern: el helper debe detectarlo.
  class UnscopedThing < ApplicationRecord
    self.table_name = "scoped_things"
    belongs_to :organization, class_name: "Identity::Organization"
  end

  setup do
    ActiveRecord::Migration.suppress_messages do
      ActiveRecord::Schema.define do
        create_table :scoped_things, temporary: true, force: true do |t|
          t.references :organization, null: false
          t.string :label
          t.timestamps
        end
      end
    end
    [ ScopedThing, UnscopedThing ].each(&:reset_column_information)

    @acme = identity_organizations(:acme)
    @globex = identity_organizations(:globex)
  end

  test "querying without an organization raises MissingOrganizationContext" do
    assert_raises(OrganizationScoped::MissingOrganizationContext) { ScopedThing.count }
    assert_raises(OrganizationScoped::MissingOrganizationContext) { ScopedThing.new }
  end

  test "the error says which model was queried" do
    error = assert_raises(OrganizationScoped::MissingOrganizationContext) { ScopedThing.all.to_a }

    assert_includes error.message, "ScopedThing"
  end

  test "a new record takes the current organization" do
    thing = Current.set(organization: @acme) { ScopedThing.create!(label: "x") }

    assert_equal @acme, thing.organization
  end

  test "queries only see the current organization" do
    Current.set(organization: @acme) { ScopedThing.create!(label: "de acme") }
    Current.set(organization: @globex) { ScopedThing.create!(label: "de globex") }

    assert_equal [ "de acme" ], Current.set(organization: @acme) { ScopedThing.pluck(:label) }
    assert_equal [ "de globex" ], Current.set(organization: @globex) { ScopedThing.pluck(:label) }
  end

  test "a job can set the organization explicitly" do
    Current.set(organization: @acme) { ScopedThing.create!(label: "x") }

    assert_equal 1, Current.set(organization: @acme) { ScopedThing.count }
  end

  test "the isolation helper passes for a scoped model" do
    assert_isolated_between_organizations ScopedThing, attributes: { label: "x" }
  end

  test "the isolation helper detects a model without the concern" do
    assert_raises(Minitest::Assertion) do
      assert_isolated_between_organizations UnscopedThing, attributes: { label: "x", organization_id: @acme.id }
    end
  end
end
