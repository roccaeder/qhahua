require "test_helper"

class Review::GroupsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @organization = identity_organizations(:acme)
    Current.set(organization: @organization) do
      @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "grupos==")
      @family = Catalog::Category.create!(name: "Salud").subcategories.create!(name: "Ortodoncia")
        .product_families.create!(name: "Alineadores", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end
  end

  test "lists the pending groups by FOB, with their suggestion" do
    item("caja", "CAJA ORGANIZADORA", fob: 100)
    item("alineador", "ALINEADOR DENTAL", fob: 900, review_reason: "suggested",
      candidate_family_ids: [ @family.id ], classification_confidence: 0.72)
    sign_in_as users(:one)

    get review_groups_path("acme")

    assert_response :success
    assert_equal [ "alineador", "caja" ], css_select("tbody tr td.font-medium").map { |cell| cell.text.strip }
    assert_select "tbody tr:first-child .pill-accent", "Salud › Ortodoncia › Alineadores"
    assert_select "tbody tr:first-child .note", "72 %"
    assert_select "tbody tr:last-child .pill", I18n.t("review.groups.new_group")
    assert_select "#pending-groups", "2"
    assert_select "#sidebar a[aria-current='page']", text: /#{I18n.t("navigation.items.review")}/
  end

  test "shows a page of groups with a link to the next one" do
    (Review::PendingGroupsQuery::PAGE_SIZE + 1).times { |i| item("grupo #{i}", "DESCRIPCION #{i}", fob: i + 1) }
    sign_in_as users(:one)

    get review_groups_path("acme")

    assert_select "#pending-groups", (Review::PendingGroupsQuery::PAGE_SIZE + 1).to_s
    assert_select "tbody tr", Review::PendingGroupsQuery::PAGE_SIZE
    more = css_select("a").find { |link| link.text == I18n.t("review.groups.index.more") }

    get more["href"]

    assert_equal [ "grupo 0" ], css_select("tbody tr td.font-medium").map { |cell| cell.text.strip }
    assert_select "a", text: I18n.t("review.groups.index.more"), count: 0
  end

  test "shows the progress and the latest decisions of the organization only" do
    item("alineador", "ALINEADOR DENTAL", fob: 300)
    item("caja", "CAJA ORGANIZADORA", fob: 100)
    sign_in_as users(:one)
    post review_decisions_path("acme"), params: { group: "alineador", family_id: @family.id }
    Current.set(organization: identity_organizations(:globex)) do
      Review::ReviewDecision.create!(user: users(:two), description_group: "ajeno", product_family_id: globex_family.id,
        descriptions_count: 1, rows_count: 9)
    end

    get review_groups_path("acme")

    assert_select "#review-progress .note", I18n.t("review.groups.index.progress", count: 1, percent: 75)
    assert_select "#review-progress [role='progressbar'][aria-valuenow='75']"
    assert_select "#recent-decisions tbody tr", 1
    assert_select "#recent-decisions td", "alineador"
    assert_select "#recent-decisions td", "Salud › Ortodoncia › Alineadores"
    assert_select "#recent-decisions td", text: "ajeno", count: 0
  end

  test "without pending groups says so" do
    sign_in_as users(:one)

    get review_groups_path("acme")

    assert_select "p", I18n.t("review.groups.index.empty")
  end

  test "a group shows its examples and offers the suggested family" do
    item("alineador", "ALINEADOR DENTAL, KIT", review_reason: "suggested", candidate_family_ids: [ @family.id ],
      classification_confidence: 0.6)
    sign_in_as users(:one)

    get review_group_path("acme", name: "alineador")

    assert_response :success
    assert_select "h1", "alineador"
    assert_select "tbody td", "ALINEADOR DENTAL, KIT"
    assert_select "form[action='#{review_decisions_path("acme")}'] select[name='family_id'] option[selected][value='#{@family.id}']"
  end

  test "without families an admin creates the first one right there, named after the group" do
    item("caja", "CAJA ORGANIZADORA")
    Current.set(organization: @organization) { @family.destroy! }
    sign_in_as users(:one)

    get review_group_path("acme", name: "caja")

    assert_response :success
    assert_select "form#assign-form select[name='family_id']", count: 0
    assert_select "form[action='#{with_new_family_review_decisions_path("acme")}']" do
      assert_select "input[name='name'][value='caja']"
      assert_select "select[name='parent_id'] option", text: "Salud › Ortodoncia"
      assert_select "input[type='submit'].btn-primary"
    end
  end

  test "without a category or a unit the admin is sent to create them" do
    item("caja", "CAJA ORGANIZADORA")
    Current.set(organization: @organization) do
      @family.destroy!
      Catalog::Unit.destroy_all
    end
    sign_in_as users(:one)

    get review_group_path("acme", name: "caja")

    assert_select "#new-family .callout-warn a[href='#{new_unit_path("acme")}']"
    assert_select "#new-family .callout-warn a[href='#{new_subcategory_path("acme")}']", count: 0
  end

  test "with families the admin can also create a new one and mark the group out of market" do
    item("caja", "CAJA ORGANIZADORA")
    sign_in_as users(:one)

    get review_group_path("acme", name: "caja")

    assert_select "form[action='#{review_decisions_path("acme")}'] input[type='checkbox'][name='out_of_market']"
    assert_select "form[action='#{review_decisions_path("acme")}'] a[href='#{product_families_path("acme")}']"
    assert_select "form[action='#{with_new_family_review_decisions_path("acme")}'] input[type='submit'].btn-secondary"
  end

  test "creating a family from the review assigns the group and marks it out of market" do
    item("caja", "CAJA ORGANIZADORA")
    sign_in_as users(:one)
    parent = Current.set(organization: @organization) { Catalog::Subcategory.find_by!(name: "Ortodoncia") }

    assert_enqueued_with(job: Ingestion::ReapplyJob) do
      post with_new_family_review_decisions_path("acme"),
        params: { group: "caja", parent_id: parent.id, name: "Cajas", unit_id: @family.unit_id, out_of_market: "1" }
    end

    assert_redirected_to review_groups_path("acme")
    Current.set(organization: @organization) do
      family = Catalog::ProductFamily.find_by!(name: "Cajas")
      memory = Review::DescriptionDecision.find_by!(description: "CAJA ORGANIZADORA")
      assert_equal [ family.id, true ], [ memory.product_family_id, memory.out_of_market ]
      assert Review::ReviewDecision.last.out_of_market
    end
  end

  test "an invalid new family is explained and nothing is created" do
    item("caja", "CAJA ORGANIZADORA")
    sign_in_as users(:one)
    parent = Current.set(organization: @organization) { Catalog::Subcategory.find_by!(name: "Ortodoncia") }

    assert_no_difference -> { Current.set(organization: @organization) { Catalog::ProductFamily.count } } do
      post with_new_family_review_decisions_path("acme"),
        params: { group: "caja", parent_id: parent.id, name: "Alineadores", unit_id: @family.unit_id }
    end

    assert_match(/Nombre/, flash[:alert])
  end

  test "an analyst assigns groups but cannot create families" do
    item("caja", "CAJA ORGANIZADORA")
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "analyst")
    sign_in_as users(:two)

    get review_group_path("acme", name: "caja")
    assert_select "form[action='#{review_decisions_path("acme")}']"
    assert_select "form[action='#{with_new_family_review_decisions_path("acme")}']", count: 0

    post with_new_family_review_decisions_path("acme"),
      params: { group: "caja", parent_id: 1, name: "Cajas", unit_id: @family.unit_id }
    assert_response :forbidden
  end

  test "a group already resolved goes back to the list" do
    sign_in_as users(:one)

    get review_group_path("acme", name: "no existe")

    assert_redirected_to review_groups_path("acme")
  end

  test "assigning a group remembers it, leaves the queue and asks to reclassify" do
    item("alineador", "ALINEADOR DENTAL")
    sign_in_as users(:one)

    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      post review_decisions_path("acme"), params: { group: "alineador", family_id: @family.id }
    end

    assert_redirected_to review_groups_path("acme")
    assert_equal I18n.t("review.decisions.create.assigned", group: "alineador"), flash[:notice]
    follow_redirect!
    assert_select "p", I18n.t("review.groups.index.empty")
  end

  test "an unknown family is explained" do
    item("alineador", "ALINEADOR DENTAL")
    sign_in_as users(:one)

    post review_decisions_path("acme"), params: { group: "alineador", family_id: 0 }

    assert_equal I18n.t("review.decisions.create.unknown_family"), flash[:alert]
  end

  test "a viewer sees the groups but cannot assign them" do
    item("alineador", "ALINEADOR DENTAL")
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "viewer")
    sign_in_as users(:two)

    get review_groups_path("acme")
    assert_select "#review-progress"
    assert_select "#recent-decisions"
    assert_select "#sidebar a[href='#{review_groups_path("acme")}'] .pill", "1"

    get review_group_path("acme", name: "alineador")
    assert_response :success
    assert_select "form[action='#{review_decisions_path("acme")}']", count: 0

    post review_decisions_path("acme"), params: { group: "alineador", family_id: @family.id }
    assert_response :forbidden
  end

  test "unchecking descriptions splits the group: only the checked ones are assigned" do
    item("alineador", "ALINEADOR DENTAL")
    item("alineador", "ALINEADOR DE ZAPATOS")
    sign_in_as users(:one)

    get review_group_path("acme", name: "alineador")
    assert_select "input[type='checkbox'][name='descriptions[]'][form='assign-form'][checked]", 2

    post review_decisions_path("acme"),
      params: { group: "alineador", family_id: @family.id, pick_descriptions: "1", descriptions: [ "ALINEADOR DENTAL" ] }

    assert_redirected_to review_groups_path("acme")
    assert_equal [ "ALINEADOR DE ZAPATOS" ], Current.set(organization: @organization) { Review::PendingGroupsQuery.new.descriptions("alineador") }
  end

  test "unchecking every description assigns nothing" do
    item("alineador", "ALINEADOR DENTAL")
    sign_in_as users(:one)

    post review_decisions_path("acme"), params: { group: "alineador", family_id: @family.id, pick_descriptions: "1" }

    assert_equal I18n.t("review.decisions.create.unknown_descriptions"), flash[:alert]
    assert_equal 0, Current.set(organization: @organization) { Review::DescriptionDecision.count }
  end

  test "checked groups are merged into one family" do
    item("alineador", "ALINEADOR DENTAL")
    item("bracket", "BRACKET METALICO")
    sign_in_as users(:one)

    get review_groups_path("acme")
    assert_select "input[type='checkbox'][name='groups[]'][form='merge-form']", 2
    assert_select "form#merge-form[action='#{merge_review_decisions_path("acme")}'] select[name='family_id']"

    assert_enqueued_jobs 1, only: Ingestion::ReapplyJob do
      post merge_review_decisions_path("acme"), params: { groups: [ "alineador", "bracket" ], family_id: @family.id }
    end

    assert_redirected_to review_groups_path("acme")
    assert_equal I18n.t("review.decisions.merge.merged", count: 2), flash[:notice]
  end

  test "without families the list explains why groups cannot be merged" do
    item("alineador", "ALINEADOR DENTAL")
    Current.set(organization: @organization) { @family.destroy! }
    sign_in_as users(:one)

    get review_groups_path("acme")

    assert_select "#no-families", text: /#{I18n.t("review.groups.index.no_families")}/
    assert_select "#no-families a[href='#{new_product_family_path("acme")}']"
    assert_select "#merge-form", count: 0
  end

  test "merging a single group is explained" do
    item("alineador", "ALINEADOR DENTAL")
    sign_in_as users(:one)

    post merge_review_decisions_path("acme"), params: { groups: [ "alineador" ], family_id: @family.id }

    assert_equal I18n.t("review.decisions.create.too_few_groups"), flash[:alert]
  end

  test "a viewer cannot merge" do
    item("alineador", "ALINEADOR DENTAL")
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "viewer")
    sign_in_as users(:two)

    get review_groups_path("acme")
    assert_select "#merge-form", count: 0

    post merge_review_decisions_path("acme"), params: { groups: [ "alineador", "otro" ], family_id: @family.id }
    assert_response :forbidden
  end

  test "the history reverts a decision and shows who did it" do
    item("alineador", "ALINEADOR DENTAL")
    sign_in_as users(:one)
    post review_decisions_path("acme"), params: { group: "alineador", family_id: @family.id }
    decision = Current.set(organization: @organization) { Review::ReviewDecision.sole }

    get review_groups_path("acme")
    assert_select "##{ActionView::RecordIdentifier.dom_id(decision)} form[action='#{revert_review_decision_path("acme", decision)}']"

    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      post revert_review_decision_path("acme", decision)
    end

    assert_redirected_to review_groups_path("acme")
    assert_equal I18n.t("review.decisions.revert.reverted", group: "alineador"), flash[:notice]
    follow_redirect!
    assert_select "#pending-groups", "1"
    assert_select "##{ActionView::RecordIdentifier.dom_id(decision)} form", count: 0
    assert_select "##{ActionView::RecordIdentifier.dom_id(decision)} .note", /#{users(:one).email_address}/
  end

  test "a viewer cannot revert, and another organization's decision is not found" do
    item("alineador", "ALINEADOR DENTAL")
    sign_in_as users(:one)
    post review_decisions_path("acme"), params: { group: "alineador", family_id: @family.id }
    decision = Current.set(organization: @organization) { Review::ReviewDecision.sole }
    foreign = Current.set(organization: identity_organizations(:globex)) do
      Review::ReviewDecision.create!(user: users(:two), description_group: "ajeno", product_family_id: globex_family.id,
        descriptions_count: 1, rows_count: 1)
    end

    post revert_review_decision_path("acme", foreign)
    assert_response :not_found

    Identity::Membership.create!(user: users(:two), organization: @organization, role: "viewer")
    sign_in_as users(:two)
    get review_groups_path("acme")
    assert_select "##{ActionView::RecordIdentifier.dom_id(decision)} form", count: 0
    post revert_review_decision_path("acme", decision)
    assert_response :forbidden
  end

  test "no clasificar takes the checked descriptions out of the queue and shows it in the history" do
    item("alineador", "ALINEADOR DENTAL")
    item("alineador", "ALINEADOR DE ZAPATOS")
    sign_in_as users(:one)

    get review_group_path("acme", name: "alineador")
    assert_select "#dismiss button[form='assign-form'][formaction='#{dismiss_review_decisions_path("acme")}'][formnovalidate]"

    assert_enqueued_with(job: Ingestion::ReapplyJob, args: [ @organization.id ]) do
      post dismiss_review_decisions_path("acme"),
        params: { group: "alineador", pick_descriptions: "1", descriptions: [ "ALINEADOR DE ZAPATOS" ], family_id: @family.id }
    end

    assert_redirected_to review_groups_path("acme")
    assert_equal I18n.t("review.decisions.dismiss.dismissed", group: "alineador"), flash[:notice]
    follow_redirect!
    assert_select "#recent-decisions td", I18n.t("review.groups.index.dismissed")
    assert_equal [ nil ], Current.set(organization: @organization) { Review::DescriptionDecision.pluck(:product_family_id) }
  end

  test "without families a group can still be left unclassified" do
    item("caja", "CAJA ORGANIZADORA")
    Current.set(organization: @organization) { @family.destroy! }
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "analyst")
    sign_in_as users(:two)

    get review_group_path("acme", name: "caja")

    assert_select "input[type='checkbox'][name='descriptions[]'][form='assign-form']", 1
    assert_select "#dismiss button"
  end

  test "a viewer cannot leave a group unclassified" do
    item("caja", "CAJA ORGANIZADORA")
    Identity::Membership.create!(user: users(:two), organization: @organization, role: "viewer")
    sign_in_as users(:two)

    get review_group_path("acme", name: "caja")
    assert_select "#dismiss", count: 0

    post dismiss_review_decisions_path("acme"), params: { group: "caja" }
    assert_response :forbidden
  end

  test "another organization's review is not reachable" do
    sign_in_as users(:one)

    get review_groups_path("globex")

    assert_response :not_found
  end

  private
    def globex_family
      Catalog::Category.create!(name: "Otra").subcategories.create!(name: "Otra")
        .product_families.create!(name: "Otra", unit: Catalog::Unit.create!(name: "Unidad", symbol: "u"))
    end

    def item(group, description, fob: 10, **attributes)
      Current.set(organization: @organization) do
        Ingestion::NormalizedImportItem.create!(import_batch: @batch, excel_row: Ingestion::NormalizedImportItem.unscoped.count + 7,
          description_group: group, commercial_description: description, fob_usd: fob,
          classification_method: "group", review_reason: "unclassified", **attributes)
      end
    end
end
