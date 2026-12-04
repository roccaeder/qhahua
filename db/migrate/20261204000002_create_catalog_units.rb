# Las unidades comparables pasan de una lista fija a una tabla que cada empresa
# administra. Las familias existentes conservan su unidad.
class CreateCatalogUnits < ActiveRecord::Migration[8.1]
  # Valor antiguo de comparable_unit => [ nombre, abreviatura ]
  LEGACY_UNITS = {
    "unit" => [ "Unidad", "und" ],
    "liter" => [ "Litro", "L" ],
    "kilogram" => [ "Kilogramo", "kg" ]
  }.freeze

  def up
    create_table :units do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.string :symbol, null: false
      t.timestamps
    end
    add_index :units, "organization_id, lower(name)", unique: true, name: "index_units_on_organization_and_name"
    add_index :units, "organization_id, lower(symbol)", unique: true, name: "index_units_on_organization_and_symbol"
    add_index :units, %i[id organization_id], unique: true

    add_reference :product_families, :unit
    LEGACY_UNITS.each { |code, (name, symbol)| move_to_units(code, name, symbol) }
    change_column_null :product_families, :unit_id, false
    add_foreign_key :product_families, :units, column: %i[unit_id organization_id], primary_key: %i[id organization_id]
    remove_column :product_families, :comparable_unit
  end

  # Una unidad creada a mano no existe en la lista antigua: vuelve como "unit".
  def down
    add_column :product_families, :comparable_unit, :string, null: false, default: "unit"
    LEGACY_UNITS.each do |code, (name, _symbol)|
      execute <<~SQL
        UPDATE product_families SET comparable_unit = #{quote(code)}
        FROM units WHERE units.id = product_families.unit_id AND units.name = #{quote(name)}
      SQL
    end
    change_column_default :product_families, :comparable_unit, from: "unit", to: nil
    remove_foreign_key :product_families, :units
    remove_reference :product_families, :unit
    drop_table :units
  end

  private
    def move_to_units(code, name, symbol)
      execute <<~SQL
        INSERT INTO units (organization_id, name, symbol, created_at, updated_at)
        SELECT DISTINCT organization_id, #{quote(name)}, #{quote(symbol)}, now(), now()
        FROM product_families WHERE comparable_unit = #{quote(code)}
      SQL
      execute <<~SQL
        UPDATE product_families SET unit_id = units.id
        FROM units
        WHERE units.organization_id = product_families.organization_id
          AND units.name = #{quote(name)} AND product_families.comparable_unit = #{quote(code)}
      SQL
    end
end
