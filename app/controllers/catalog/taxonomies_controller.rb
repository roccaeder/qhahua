module Catalog
  class TaxonomiesController < ApplicationController
    include OrganizationContext

    def show
      authorize Category, :index?
      @categories = Catalog.taxonomy_for(Current.organization).value
    end
  end
end
