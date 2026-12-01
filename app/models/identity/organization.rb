module Identity
  # Una empresa cliente. Es la dueña de todos los datos de negocio (organization_id).
  class Organization < ApplicationRecord
    SLUG_FORMAT = /\A[a-z0-9]+(-[a-z0-9]+)*\z/

    has_many :memberships, class_name: "Identity::Membership", dependent: :destroy
    has_many :users, through: :memberships

    before_validation :generate_slug, if: -> { slug.blank? }

    validates :name, presence: true
    validates :slug, presence: true, uniqueness: true, format: { with: SLUG_FORMAT }

    def to_param
      slug
    end

    private
      # Se quitan los puntos antes para que "S.A.C." quede "sac" y no "s-a-c".
      def generate_slug
        self.slug = name.to_s.delete(".").parameterize
      end
  end
end
