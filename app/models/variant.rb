class Variant < ApplicationRecord
  belongs_to :product

  has_many :inventory_items
  has_many :reservations

  validates :sku, presence: true, uniqueness: { scope: :product_id }
  validates :name, presence: true
end
