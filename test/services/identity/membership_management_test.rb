require "test_helper"

class Identity::MembershipManagementTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @acme = identity_organizations(:acme)
    @owner = identity_memberships(:one_acme)
  end

  test "inviting a new email creates the user and the membership" do
    result = nil

    assert_enqueued_emails 1 do
      assert_difference [ "User.count", "Identity::Membership.count" ], 1 do
        result = invite(" Nueva@Example.com ")
      end
    end

    assert_equal "nueva@example.com", result.value.user.email_address
    assert result.value.analyst?
  end

  test "inviting an existing user only creates the membership" do
    assert_no_difference "User.count" do
      assert_difference "Identity::Membership.count", 1 do
        assert invite(users(:two).email_address).success?
      end
    end
  end

  test "inviting the same person twice does not duplicate anything" do
    invite("nueva@example.com")

    assert_no_enqueued_emails do
      assert_no_difference [ "User.count", "Identity::Membership.count" ] do
        assert_equal :already_member, invite("NUEVA@example.com").error
      end
    end
  end

  test "rejects an invalid email or role without creating anything" do
    assert_no_difference [ "User.count", "Identity::Membership.count" ] do
      assert_equal :invalid_email, invite("no-es-correo").error
      assert_equal :invalid_role, invite("a@example.com", role: "boss").error
    end
  end

  test "the last owner cannot be demoted or removed" do
    assert_equal :last_owner, Identity.change_role(membership: @owner, role: "admin").error
    assert_equal :last_owner, Identity.remove_member(membership: @owner).error
    assert @owner.reload.owner?
  end

  test "with a second owner the first one can be demoted" do
    invite("socia@example.com", role: "owner")

    assert Identity.change_role(membership: @owner, role: "admin").success?
    assert @owner.reload.admin?
  end

  test "removing a member keeps the user" do
    membership = invite(users(:two).email_address).value

    assert Identity.remove_member(membership: membership).success?
    assert_not Identity::Membership.exists?(membership.id)
    assert User.exists?(users(:two).id)
  end

  private
    def invite(email, role: "analyst")
      Identity.invite_member(organization: @acme, email_address: email, role: role)
    end
end
