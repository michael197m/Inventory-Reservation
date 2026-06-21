require "rails_helper"

RSpec.describe Location, type: :model do
  describe "associations" do
    it { is_expected.to have_many(:inventory_items) }
    it { is_expected.to have_many(:reservations) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:name) }
  end
end
