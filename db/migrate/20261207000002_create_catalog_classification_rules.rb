# Reglas: "si la descripción contiene estas palabras, es de esta familia".
# Python las aplica al clasificar.
#
# match_key: el texto sin mayúsculas ni tildes, para que "Termo" y "TÉRMO" no
# se registren dos veces.
class CreateCatalogClassificationRules < ActiveRecord::Migration[8.1]
  def change
    add_index :product_families, %i[id organization_id], unique: true

    create_table :classification_rules do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :product_family, null: false
      t.string :name, null: false
      t.string :match_key, null: false
      t.timestamps
    end
    add_index :classification_rules, %i[organization_id match_key], unique: true
    add_foreign_key :classification_rules, :product_families,
      column: %i[product_family_id organization_id], primary_key: %i[id organization_id]
  end
end
