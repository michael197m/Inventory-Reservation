FactoryBot.define do
  factory :inventory_item do
    variant
    location
    available_quantity { 100 }
    reserved_quantity { 0 }
    committed_quantity { 0 }
  end
end
