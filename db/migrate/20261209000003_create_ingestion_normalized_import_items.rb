# Las filas del Excel de Veritrade ya leídas, clasificadas y con sus atributos.
# Las escribe el worker de Python (una carga reemplaza las filas de su lote);
# Rails solo las lee. Ninguna fila se descarta: las que tienen problemas llevan
# row_errors o un review_reason.
#
# Las referencias al catálogo usan (id, organization_id): una fila nunca puede
# apuntar a una familia, material o marca de otra empresa. Sin particionar
# (decisión del 8-dic-2026): índice por empresa y mes.
class CreateIngestionNormalizedImportItems < ActiveRecord::Migration[8.1]
  AMOUNT = { precision: 20, scale: 6 }.freeze

  def change
    add_index :materials, %i[id organization_id], unique: true
    add_index :brands, %i[id organization_id], unique: true

    create_table :normalized_import_items do |t|
      t.references :organization, null: false, foreign_key: true, index: false
      t.references :import_batch, null: false, foreign_key: true
      t.integer :excel_row, null: false
      t.date :period_month

      # Columnas del Excel (pipeline/src/qhahua_etl/ingestion/veritrade.py)
      t.string :tariff_code
      t.string :tariff_description
      t.string :customs_office
      t.string :declaration_number
      t.date :declared_on
      t.date :arrives_on
      t.string :manifest_number
      t.string :importer_tax_id
      t.string :importer_name
      t.string :supplier_name
      t.decimal :gross_weight_kg, **AMOUNT
      t.decimal :net_weight_kg, **AMOUNT
      t.decimal :quantity_1, **AMOUNT
      t.string :unit_1
      t.decimal :quantity_2, **AMOUNT
      t.string :unit_2
      t.decimal :fob_usd, **AMOUNT
      t.decimal :freight_usd, **AMOUNT
      t.decimal :cfr_usd, **AMOUNT
      t.decimal :insurance_usd, **AMOUNT
      t.decimal :cif_usd, **AMOUNT
      t.string :origin_country
      t.string :purchase_country
      t.string :loading_port
      t.string :transport_mode
      t.string :carrier_agency
      t.string :customs_agent
      t.string :bank
      t.string :warehouse
      t.string :goods_condition
      t.text :commercial_description
      t.decimal :ad_valorem_usd, **AMOUNT
      t.decimal :igv_usd, **AMOUNT
      t.decimal :isc_usd, **AMOUNT
      t.decimal :ipm_usd, **AMOUNT
      t.decimal :specific_duties_usd, **AMOUNT
      t.decimal :surcharge_usd, **AMOUNT
      t.decimal :antidumping_usd, **AMOUNT
      t.date :shipped_on
      t.text :description_1
      t.text :description_2
      t.text :description_3
      t.text :description_4
      t.text :description_5
      t.string :shipping_line
      t.string :origin_freight_agent
      t.string :destination_freight_agent
      t.string :customs_channel

      # Calculado: (CIF + derechos sin IGV ni IPM) / Qty 1
      t.decimal :landed_unit_usd, **AMOUNT

      # Atributos leídos de la descripción
      t.decimal :capacity_ml, precision: 12, scale: 0
      t.bigint :material_id
      t.bigint :brand_id
      t.string :ambiguous_attributes, array: true, null: false, default: []

      # Clasificación
      t.bigint :product_family_id
      t.decimal :classification_confidence, precision: 4, scale: 3
      t.string :classification_method
      t.string :review_reason
      t.bigint :candidate_family_ids, array: true, null: false, default: []
      t.boolean :is_outlier, null: false, default: false

      # [{ "column": "Fecha", "message": "no es una fecha" }]
      t.jsonb :row_errors, null: false, default: []

      # Con valor por defecto: el COPY de Python no las envía.
      t.timestamps default: -> { "CURRENT_TIMESTAMP" }
    end

    add_index :normalized_import_items, %i[organization_id period_month]
    add_index :normalized_import_items, %i[organization_id product_family_id]
    add_index :normalized_import_items, %i[organization_id importer_name]
    add_index :normalized_import_items, :product_family_id
    add_index :normalized_import_items, :material_id
    add_index :normalized_import_items, :brand_id

    add_foreign_key :normalized_import_items, :product_families,
      column: %i[product_family_id organization_id], primary_key: %i[id organization_id]
    add_foreign_key :normalized_import_items, :materials,
      column: %i[material_id organization_id], primary_key: %i[id organization_id]
    add_foreign_key :normalized_import_items, :brands,
      column: %i[brand_id organization_id], primary_key: %i[id organization_id]

    add_check_constraint :normalized_import_items,
      "classification_method IS NULL OR classification_method IN ('rule', 'similarity')",
      name: "normalized_import_items_method_valid"
    add_check_constraint :normalized_import_items,
      "review_reason IS NULL OR review_reason IN ('ambiguous', 'unclassified')",
      name: "normalized_import_items_review_reason_valid"
  end
end
