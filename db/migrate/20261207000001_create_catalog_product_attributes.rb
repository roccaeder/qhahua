# Materiales y marcas: permiten comparar lo comparable dentro de una familia.
# La capacidad no tiene tabla: se lee de la descripción de cada registro.
class CreateCatalogProductAttributes < ActiveRecord::Migration[8.1]
  def change
    create_table :materials do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
    end
    add_index :materials, "organization_id, lower(name)", unique: true, name: "index_materials_on_organization_and_name"

    create_table :brands do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
    end
    add_index :brands, "organization_id, lower(name)", unique: true, name: "index_brands_on_organization_and_name"
  end
end
