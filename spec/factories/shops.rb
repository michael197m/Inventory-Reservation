FactoryBot.define do
  factory :shop do
    sequence(:name) { |number| "Shop #{number}" }
  end
end
