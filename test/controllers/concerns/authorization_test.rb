require "test_helper"

class AuthorizationTest < ActionDispatch::IntegrationTest
  # Controlador de prueba con una acción para cada caso del concern.
  class ProbeController < ApplicationController
    include OrganizationContext

    def allowed
      authorize Current.organization, :show?
      render inline: "<%= allowed_to?(Current.organization, :destroy?) ? 'puede-borrar' : 'no-puede-borrar' %>"
    end

    def denied
      authorize Current.organization, :destroy?
      head :ok
    end

    def forgotten
      head :ok
    end
  end

  test "an allowed action goes through and the view can ask the policy" do
    with_probe_routes do
      sign_in_as users(:one)

      get "/o/acme/probe/allowed"

      assert_response :success
      assert_equal "puede-borrar", response.body
    end
  end

  test "the view hides what the role cannot do" do
    with_probe_routes do
      Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: :viewer)
      sign_in_as users(:two)

      get "/o/acme/probe/allowed"

      assert_equal "no-puede-borrar", response.body
    end
  end

  test "a denied action answers 403 with the page in Spanish" do
    with_probe_routes do
      Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: :admin)
      sign_in_as users(:two)

      get "/o/acme/probe/denied"

      assert_response :forbidden
      assert_select "h1", I18n.t("authorization.forbidden.title")
    end
  end

  test "an action that forgets to authorize fails" do
    with_probe_routes do
      sign_in_as users(:one)

      assert_raises(Authorization::MissingAuthorization) { get "/o/acme/probe/forgotten" }
    end
  end

  private
    def with_probe_routes(&block)
      with_routing do |set|
        set.draw do
          scope "/o/:slug" do
            get "probe/allowed", to: "authorization_test/probe#allowed"
            get "probe/denied", to: "authorization_test/probe#denied"
            get "probe/forgotten", to: "authorization_test/probe#forgotten"
          end
          resource :session
          get "/o/:slug", to: "identity/organizations#show", as: :organization
          get "/o/:slug/members", to: "identity/members#index", as: :members
          root "identity/home#show"
        end
        block.call
      end
    end
end
