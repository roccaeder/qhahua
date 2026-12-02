module Identity
  # Regla "toda empresa conserva al menos un owner". Se bloquea la fila de la
  # empresa para que dos cambios simultáneos no la dejen sin dueño.
  module OwnerGuard
    private
      def keeping_an_owner(membership, stays_owner:)
        membership.organization.with_lock do
          membership.reload
          next Result.failure(:last_owner) if !stays_owner && last_owner?(membership)

          yield
          Result.ok(membership)
        end
      end

      def last_owner?(membership)
        membership.owner? && Membership.owner.where(organization_id: membership.organization_id).one?
      end
  end
end
