require "test_helper"

class Identity::MembersControllerTest < ActionDispatch::IntegrationTest
  setup { @owner = identity_memberships(:one_acme) }

  test "an owner sees the members and the invite form" do
    sign_in_as users(:one)

    get members_path("acme")

    assert_response :success
    assert_select "##{dom_id(@owner)} td", users(:one).email_address
    assert_select "#invite-form option[value='owner']"
    assert_select "#invite-form label:not(.sr-only)", I18n.t("identity.members.index.invite_label")
    assert_select "#sidebar a[href='#{members_path("acme")}']"
  end

  test "the role is saved when chosen, after confirming, without a save button" do
    viewer = join_acme(:viewer)
    sign_in_as users(:one)

    get members_path("acme")

    form = "##{dom_id(viewer)} form[data-controller='autosubmit']"
    assert_select "#{form}[data-autosubmit-confirm-value]"
    assert_select "#{form} select[data-action='autosubmit#submit']"
    assert_select "#{form} input[type='submit']", count: 0
  end

  test "an admin cannot offer the owner role or touch an owner" do
    join_acme(:admin)
    sign_in_as users(:two)

    get members_path("acme")

    assert_select "#invite-form option[value='owner']", count: 0
    assert_select "##{dom_id(@owner)} form", count: 0

    patch member_path("acme", @owner), params: { role: "viewer" }
    assert_response :forbidden

    delete member_path("acme", @owner)
    assert_response :forbidden

    post members_path("acme"), params: { email_address: "x@example.com", role: "owner" }
    assert_response :forbidden
  end

  %i[analyst viewer].each do |role|
    test "a #{role} cannot see or manage members" do
      join_acme(role)
      sign_in_as users(:two)

      get import_batches_path("acme")
      assert_select "#sidebar a[href='#{members_path("acme")}']", count: 0

      get members_path("acme")
      assert_response :forbidden

      assert_no_difference "Identity::Membership.count" do
        post members_path("acme"), params: { email_address: "x@example.com", role: "viewer" }
      end
      assert_response :forbidden
    end
  end

  test "invites, changes the role and removes" do
    sign_in_as users(:one)

    post members_path("acme"), params: { email_address: "nueva@example.com", role: "viewer" }
    membership = User.find_by!(email_address: "nueva@example.com").memberships.sole
    assert_redirected_to members_path("acme")

    patch member_path("acme", membership), params: { role: "analyst" }
    assert membership.reload.analyst?

    delete member_path("acme", membership)
    assert_not Identity::Membership.exists?(membership.id)
  end

  test "shows why the last owner cannot be removed" do
    sign_in_as users(:one)

    delete member_path("acme", @owner)

    assert_redirected_to members_path("acme")
    assert_equal I18n.t("identity.members.errors.last_owner"), flash[:alert]
  end

  test "leaving the company goes to the start page" do
    join_acme(:owner)
    sign_in_as users(:one)

    delete member_path("acme", @owner)

    assert_redirected_to root_path
  end

  test "memberships of another organization are not reachable" do
    foreign = identity_memberships(:two_globex)
    sign_in_as users(:one)

    patch member_path("acme", foreign), params: { role: "owner" }
    assert_response :not_found

    delete member_path("acme", foreign)
    assert_response :not_found

    get members_path("globex")
    assert_response :not_found
    assert foreign.reload.viewer?
  end

  test "limits the invitations per minute" do
    sign_in_as users(:one)
    10.times { |i| post members_path("acme"), params: { email_address: "p#{i}@example.com", role: "viewer" } }

    assert_no_difference "Identity::Membership.count" do
      post members_path("acme"), params: { email_address: "otra@example.com", role: "viewer" }
    end
    assert_equal I18n.t("identity.members.errors.rate_limited"), flash[:alert]
  end

  private
    def join_acme(role)
      Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: role)
    end

    def dom_id(record)
      ActionView::RecordIdentifier.dom_id(record)
    end
end
