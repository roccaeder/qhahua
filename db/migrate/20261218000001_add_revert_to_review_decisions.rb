# Deshacer una decisión de la revisión (#94).
#
# - review_decisions: quién la deshizo y cuándo; el historial la conserva.
# - description_decisions: qué decisión guardó cada descripción en la memoria,
#   para borrar exactamente esas al deshacer (también si separó o fusionó).
#   Las guardadas antes de este cambio quedan sin decisión y no se deshacen.
class AddRevertToReviewDecisions < ActiveRecord::Migration[8.1]
  def change
    add_column :review_decisions, :reverted_at, :datetime
    add_reference :review_decisions, :reverted_by, foreign_key: { to_table: :users }
    add_reference :description_decisions, :review_decision, foreign_key: true
  end
end
