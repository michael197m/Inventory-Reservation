FactoryBot.define do
  factory :location do
    sequence(:name) { |number| "Location #{number}" }
  end
end
