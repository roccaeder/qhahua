module Identity
  # Quita la membresía, no el usuario: puede pertenecer a otras empresas.
  class RemoveMember
    include OwnerGuard

    def call(membership:)
      keeping_an_owner(membership, stays_owner: false) do
        membership.destroy!
      end
    end
  end
end
