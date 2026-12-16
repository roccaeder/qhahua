# Revisión por grupo (#91).
#
# - description_decisions: la memoria. Qué subcategoría decidió una persona
#   para cada descripción; el worker la aplica antes que las reglas.
# - review_decisions: el historial. Quién asignó qué grupo y cuándo.
#
# Las filas que se reclasifican por una decisión llevan el método "manual".
class CreateReviewDecisions < ActiveRecord::Migration[8.1]
  METHOD_CHECK = "normalized_import_items_method_valid"

  def up
    create_table :description_decisions do |t|
      t.references :organization, null: false, foreign_key: true
      # Tal como quedó en normalized_import_items.commercial_description.
      t.text :description, null: false
      t.bigint :product_family_id, null: false
      t.references :decided_by, null: false, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :description_decisions, %i[organization_id description], unique: true
    add_index :description_decisions, :product_family_id
    add_family_foreign_key :description_decisions

    create_table :review_decisions do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :description_group, null: false
      t.bigint :product_family_id, null: false
      t.integer :descriptions_count, null: false
      t.integer :rows_count, null: false
      t.timestamps
    end
    add_index :review_decisions, :product_family_id
    add_family_foreign_key :review_decisions

    replace_method_check %w[rule similarity group manual]
  end

  def down
    replace_method_check %w[rule similarity group]
    drop_table :review_decisions
    drop_table :description_decisions
  end

  private
    def add_family_foreign_key(table)
      add_foreign_key table, :product_families,
        column: %i[product_family_id organization_id], primary_key: %i[id organization_id]
    end

    def replace_method_check(methods)
      remove_check_constraint :normalized_import_items, name: METHOD_CHECK
      add_check_constraint :normalized_import_items,
        "classification_method IS NULL OR classification_method IN (#{methods.map { |m| connection.quote(m) }.join(', ')})",
        name: METHOD_CHECK
    end
end
