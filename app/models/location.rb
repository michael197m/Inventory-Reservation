class Location < ApplicationRecord
  has_many :inventory_items
  has_many :reservations

  validates :name, presence: true
end
