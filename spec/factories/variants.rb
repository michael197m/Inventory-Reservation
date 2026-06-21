FactoryBot.define do
  factory :variant do
    product
    sequence(:sku) { |number| "SKU-#{number}" }
    sequence(:name) { |number| "Variant #{number}" }
  end
end
