shop = Shop.find_or_create_by!(name: "Demo Shop")
product = Product.find_or_create_by!(shop:, name: "Ruby Hoodie")

small_variant = Variant.find_or_create_by!(
  product:,
  sku: "RUBY-HOODIE-S",
  name: "Ruby Hoodie - Small"
)
large_variant = Variant.find_or_create_by!(
  product:,
  sku: "RUBY-HOODIE-L",
  name: "Ruby Hoodie - Large"
)

ottawa = Location.find_or_create_by!(name: "Ottawa Warehouse")
toronto = Location.find_or_create_by!(name: "Toronto Warehouse")

inventory = [
  [ small_variant, ottawa, 10 ],
  [ large_variant, ottawa, 5 ],
  [ small_variant, toronto, 8 ],
  [ large_variant, toronto, 3 ]
]

inventory.each do |variant, location, available_quantity|
  inventory_item = InventoryItem.find_or_create_by!(variant:, location:)
  inventory_item.update!(available_quantity:)
end
