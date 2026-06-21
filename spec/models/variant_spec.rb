require "rails_helper"

RSpec.describe Variant, type: :model do
  subject(:variant) { build(:variant) }

  describe "associations" do
    it { is_expected.to belong_to(:product) }
    it { is_expected.to have_many(:inventory_items) }
    it { is_expected.to have_many(:reservations) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:sku) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_uniqueness_of(:sku).scoped_to(:product_id) }
  end
end
