# Taxonomía de tres niveles: categoría → subcategoría → familia.
#
# Las claves foráneas incluyen organization_id: la base de datos impide que un
# nivel cuelgue de un padre de otra empresa.
class CreateCatalogTaxonomy < ActiveRecord::Migration[8.1]
  def change
    create_table :categories do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
    end
    add_index :categories, "organization_id, lower(name)", unique: true, name: "index_categories_on_organization_and_name"
    add_index :categories, %i[id organization_id], unique: true

    create_table :subcategories do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :category, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :subcategories, "category_id, lower(name)", unique: true, name: "index_subcategories_on_category_and_name"
    add_index :subcategories, %i[id organization_id], unique: true
    add_foreign_key :subcategories, :categories,
      column: %i[category_id organization_id], primary_key: %i[id organization_id]

    create_table :product_families do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :subcategory, null: false
      t.string :name, null: false
      t.string :comparable_unit, null: false
      t.timestamps
    end
    add_index :product_families, "subcategory_id, lower(name)", unique: true, name: "index_product_families_on_subcategory_and_name"
    add_foreign_key :product_families, :subcategories,
      column: %i[subcategory_id organization_id], primary_key: %i[id organization_id]
  end
end
