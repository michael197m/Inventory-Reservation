FactoryBot.define do
  factory :reservation do
    shop
    variant
    location
    quantity { 1 }
    status { "reserved" }
    sequence(:idempotency_key) { |number| "reservation-#{number}" }
    expires_at { 1.hour.from_now }
  end
end
