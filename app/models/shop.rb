class Shop < ApplicationRecord
  has_many :products
  has_many :reservations

  validates :name, presence: true
end
