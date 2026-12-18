module Review
  # "No clasificar": la persona decide que un grupo (o algunas de sus
  # descripciones) no va al catálogo. Se recuerda sin subcategoría, así sale de
  # la cola y no vuelve en las cargas siguientes; se deshace desde el historial.
  # Las filas siguen en Registros y cuentan en los totales.
  class DismissGroup
    def initialize(assign: AssignFamily.new)
      @assign = assign
    end

    def call(user:, group:, descriptions: nil)
      result = @assign.assign(user:, group:, family_id: nil, descriptions:)
      @assign.announce(result.value) if result.success?
      result
    end
  end
end
