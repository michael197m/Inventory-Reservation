FactoryBot.define do
  factory :product do
    shop
    sequence(:name) { |number| "Product #{number}" }
  end
end
