require "test_helper"

class NavigationTest < ActionDispatch::IntegrationTest
  test "without a session there is no menu" do
    get new_session_path

    assert_select "#sidebar", count: 0
  end

  test "an owner sees every section, with the unbuilt ones as soon and without link" do
    sign_in_as users(:one)

    get import_batches_path("acme")

    %w[market analysis].each do |key|
      assert_select "#sidebar span", text: /#{I18n.t("navigation.items.#{key}")}/
      assert_select "#sidebar a", text: /#{I18n.t("navigation.items.#{key}")}/, count: 0
    end
    assert_select "#sidebar em", text: I18n.t("navigation.soon"), count: 2
    # Las que funcionan primero; las que vienen, juntas al final.
    assert_equal I18n.t("navigation.sections.upcoming"), css_select("#sidebar nav h2").last.text
    assert_select "#sidebar nav > div:last-child span", count: 2
    assert_select "#sidebar h2", text: I18n.t("navigation.sections.intelligence"), count: 0
    assert_select "#sidebar a[href='#{import_batches_path("acme")}']", text: /#{I18n.t("navigation.items.upload")}/
    assert_select "#sidebar a[href='#{review_groups_path("acme")}']", text: /#{I18n.t("navigation.items.review")}/
    assert_select "#sidebar a[href='#{members_path("acme")}']"
    assert_select "#sidebar p", users(:one).email_address
    assert_select "#sidebar form[action='#{session_path}'] button", I18n.t("navigation.sign_out")
  end

  test "marks the current section" do
    sign_in_as users(:one)

    get import_batches_path("acme")
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.upload")}/

    get members_path("acme")
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.members")}/
  end

  test "the review item shows how many groups are pending, and nothing when there are none" do
    sign_in_as users(:one)
    review_link = "#sidebar a[href='#{review_groups_path("acme")}']"

    get import_batches_path("acme")
    assert_select "#{review_link} .pill", count: 0

    organization = identity_organizations(:acme)
    Current.set(organization: organization) do
      batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "menu==")
      %w[caja caja alineador].each.with_index(7) do |group, row|
        Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: row, description_group: group,
          commercial_description: group.upcase, classification_method: "group", review_reason: "unclassified")
      end
    end

    get import_batches_path("acme")
    assert_select "#{review_link} .pill", "2"
  end

  test "a viewer does not see the administration section" do
    sign_in_as users(:two)

    get import_batches_path("globex")

    assert_select "#sidebar h2", text: I18n.t("navigation.sections.data")
    assert_select "#sidebar h2", text: I18n.t("navigation.sections.administration"), count: 0
  end

  test "without an organization shows only the brand, the user and sign out" do
    users(:one).memberships.destroy_all
    sign_in_as users(:one)

    get root_path

    assert_select "#sidebar nav a, #sidebar nav span", count: 0
    assert_select "#sidebar form[action='#{session_path}'] button"
  end

  test "the menu button is linked to the menu and starts closed" do
    sign_in_as users(:one)

    get import_batches_path("acme")

    assert_select "button[aria-controls='sidebar'][aria-expanded='false']"
  end
end
