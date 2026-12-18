# Quién escucha qué evento. Todas las suscripciones viven aquí, así se ve de un
# vistazo cómo se relacionan los módulos (ver CLAUDE.md §2 y app/shared/event_bus.rb).
#
# Cada suscriptor solo encola un job; el trabajo pesado nunca corre dentro de la
# notificación. Las clases de los jobs se resuelven al llegar el evento, así que
# siempre se usa su versión más reciente, también después de recargar en desarrollo.
#
# Ejemplo:
#
#   EventBus.subscribe("ingestion.batch_completed") do |payload|
#     Analytics::RefreshRollupsJob.perform_later(payload[:organization_id])
#   end

# Review → Ingestion: una decisión de la revisión cambia cómo se clasifican
# las filas ya cargadas; el worker las reclasifica.
EventBus.subscribe("review.decided") do |payload|
  Ingestion::ReapplyJob.perform_later(payload[:organization_id])
end

# Deshacer una decisión también cambia la clasificación de esas filas.
EventBus.subscribe("review.reverted") do |payload|
  Ingestion::ReapplyJob.perform_later(payload[:organization_id])
end

# Catalog → Ingestion: una regla nueva desde la revisión también cambia la
# clasificación de las filas ya cargadas.
EventBus.subscribe("catalog.rule_added") do |payload|
  Ingestion::ReapplyJob.perform_later(payload[:organization_id])
end
