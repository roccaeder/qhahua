module Catalog
  class Material < ApplicationRecord
    include NamedRecord

    unique_name_within :organization_id
  end
end
