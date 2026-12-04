# Comprueba que una empresa no puede ver ni tocar los registros de otra.
# Cada modelo de negocio nuevo lo usa con una línea:
#
#   test "isolates organizations" do
#     assert_isolated_between_organizations ImportBatch, attributes: { filename: "a.xlsx" }
#   end
module OrganizationIsolationHelper
  # attributes puede ser un lambda cuando necesita crear antes un padre en la
  # misma empresa: -> { { category: Catalog::Category.create!(name: "A") } }
  def assert_isolated_between_organizations(model, attributes: {})
    organization_a = Identity::Organization.create!(name: "Aislamiento A")
    organization_b = Identity::Organization.create!(name: "Aislamiento B")
    record = Current.set(organization: organization_a) do
      model.create!(attributes.respond_to?(:call) ? attributes.call : attributes)
    end

    Current.set(organization: organization_a) do
      assert model.exists?(record.id), "#{model} debe ser visible para su propia empresa"
    end

    Current.set(organization: organization_b) do
      assert_not model.exists?(record.id), "#{model}: otra empresa puede verlo con exists?"
      assert_empty model.all.to_a, "#{model}: otra empresa lo lista con all"
      assert_raises(ActiveRecord::RecordNotFound, "#{model}: otra empresa lo carga con find") { model.find(record.id) }
      assert_equal 0, model.where(id: record.id).update_all(updated_at: Time.current), "#{model}: otra empresa puede modificarlo"
      assert_equal 0, model.where(id: record.id).delete_all, "#{model}: otra empresa puede borrarlo"
    end

    assert model.unscoped.exists?(record.id), "#{model}: el registro de A debe seguir existiendo"
  end
end

ActiveSupport.on_load(:active_support_test_case) { include OrganizationIsolationHelper }
