require "test_helper"

class Identity::MembershipTest < ActiveSupport::TestCase
  test "a user has only one membership per organization" do
    duplicate = Identity::Membership.new(
      user: users(:one), organization: identity_organizations(:acme), role: :viewer
    )

    assert_not duplicate.valid?
    assert duplicate.errors.of_kind?(:user_id, :taken)
  end

  test "a user can belong to several organizations with different roles" do
    membership = Identity::Membership.create!(
      user: users(:one), organization: identity_organizations(:globex), role: :analyst
    )

    assert membership.analyst?
    assert_equal %w[acme globex], users(:one).organizations.order(:slug).pluck(:slug)
  end

  test "accepts only the four roles" do
    assert_equal %w[owner admin analyst viewer], Identity::Membership.roles.keys

    membership = Identity::Membership.new(user: users(:two), organization: identity_organizations(:acme), role: "boss")
    assert_not membership.valid?
  end

  test "requires a role" do
    membership = Identity::Membership.new(user: users(:two), organization: identity_organizations(:acme))

    assert_not membership.valid?
  end

  test "at_least? follows the hierarchy viewer < analyst < admin < owner" do
    admin = Identity::Membership.new(role: :admin)

    assert admin.at_least?(:viewer)
    assert admin.at_least?(:admin)
    assert_not admin.at_least?(:owner)
  end
end
