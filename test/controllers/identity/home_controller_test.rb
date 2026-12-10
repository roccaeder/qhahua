require "test_helper"

class Identity::HomeControllerTest < ActionDispatch::IntegrationTest
  test "requires a signed in user" do
    get root_path

    assert_redirected_to new_session_path
  end

  test "after signing in, returns to the page that was requested" do
    get import_batches_path("acme")
    post session_path, params: { email_address: users(:one).email_address, password: "password" }

    assert_redirected_to import_batches_url("acme")
  end

  test "without organizations shows a clear message" do
    users(:one).memberships.destroy_all
    sign_in_as users(:one)

    get root_path

    assert_response :success
    assert_select "h1", I18n.t("identity.home.show.title")
    assert_select "#organization-switcher", count: 0
    assert_select "form[action='#{session_path}'] button", I18n.t("navigation.sign_out")
  end

  test "with one organization goes straight in, without a switcher" do
    sign_in_as users(:one)

    get root_path
    assert_redirected_to organization_path("acme")

    2.times { follow_redirect! } # a la empresa y de ahí a su carga de archivos
    assert_select "#current-organization", "Acme S.A.C."
    assert_select "#organization-switcher", count: 0
  end

  test "with several organizations the first by name is selected by default" do
    join_globex(role: :viewer)
    sign_in_as users(:one)

    get root_path
    assert_redirected_to organization_path("acme")

    2.times { follow_redirect! }
    assert_select "#organization-switcher summary", "Acme S.A.C."
    assert_select "#organization-switcher a[aria-current='true']", text: /Acme/
  end

  test "the switcher lists only the own organizations, with the role in each" do
    join_globex(role: :viewer)
    Identity::Organization.create!(name: "Ajena")
    sign_in_as users(:one)

    get import_batches_path("acme")

    assert_select "#organization-switcher li", count: 2
    assert_select "#organization-switcher a[href='#{organization_path("globex")}']", text: /Lector/
    assert_select "#organization-switcher", text: /Ajena/, count: 0
  end

  test "remembers the last organization used" do
    join_globex(role: :viewer)
    sign_in_as users(:one)

    get import_batches_path("globex")
    get root_path

    assert_redirected_to organization_path("globex")
  end

  test "ignores the last organization when no longer a member" do
    membership = join_globex(role: :viewer)
    sign_in_as users(:one)
    get import_batches_path("globex")

    membership.destroy!
    get root_path

    assert_redirected_to organization_path("acme")
  end

  private
    def join_globex(role:)
      Identity::Membership.create!(user: users(:one), organization: identity_organizations(:globex), role: role)
    end
end
