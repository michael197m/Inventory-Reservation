require "rails_helper"

RSpec.describe InventoryItem, type: :model do
  subject(:inventory_item) { build(:inventory_item) }

  describe "associations" do
    it { is_expected.to belong_to(:variant) }
    it { is_expected.to belong_to(:location) }
  end

  describe "validations" do
    it { is_expected.to validate_numericality_of(:available_quantity).only_integer.is_greater_than_or_equal_to(0) }
    it { is_expected.to validate_numericality_of(:reserved_quantity).only_integer.is_greater_than_or_equal_to(0) }
    it { is_expected.to validate_numericality_of(:committed_quantity).only_integer.is_greater_than_or_equal_to(0) }
    it { is_expected.to validate_uniqueness_of(:variant_id).scoped_to(:location_id) }

    it "requires available quantity to cover allocated inventory" do
      inventory_item = build(
        :inventory_item,
        available_quantity: 4,
        reserved_quantity: 3,
        committed_quantity: 2
      )

      expect(inventory_item).not_to be_valid
      expect(inventory_item.errors[:available_quantity])
        .to include("must cover reserved and committed quantities")
    end
  end

  describe "#remaining_quantity" do
    it "subtracts reserved and committed quantities from available quantity" do
      inventory_item = build(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 3,
        committed_quantity: 2
      )

      expect(inventory_item.remaining_quantity).to eq(5)
    end
  end

  describe "#can_reserve?" do
    subject(:inventory_item) do
      build(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 3,
        committed_quantity: 2
      )
    end

    it "returns true when enough inventory remains" do
      expect(inventory_item.can_reserve?(5)).to be(true)
    end

    it "returns false when the requested quantity exceeds remaining inventory" do
      expect(inventory_item.can_reserve?(6)).to be(false)
    end

    it "returns false for a non-positive quantity" do
      expect(inventory_item.can_reserve?(0)).to be(false)
    end
  end

  describe "#reserve!" do
    it "increments and persists reserved quantity" do
      inventory_item = create(:inventory_item, available_quantity: 10, reserved_quantity: 2)

      expect { inventory_item.reserve!(3) }
        .to change { inventory_item.reload.reserved_quantity }
        .from(2).to(5)
    end

    it "rejects a quantity that exceeds remaining inventory" do
      inventory_item = create(:inventory_item, available_quantity: 5, reserved_quantity: 4)

      expect { inventory_item.reserve!(2) }.to raise_error(ArgumentError)
      expect(inventory_item.reload.reserved_quantity).to eq(4)
    end
  end

  describe "#release_reserved!" do
    it "decrements and persists reserved quantity" do
      inventory_item = create(:inventory_item, reserved_quantity: 5)

      expect { inventory_item.release_reserved!(3) }
        .to change { inventory_item.reload.reserved_quantity }
        .from(5).to(2)
    end

    it "does not allow reserved quantity to go negative" do
      inventory_item = create(:inventory_item, reserved_quantity: 2)

      expect { inventory_item.release_reserved!(3) }.to raise_error(ArgumentError)
      expect(inventory_item.reload.reserved_quantity).to eq(2)
    end
  end

  describe "#commit_reserved!" do
    it "moves reserved quantity to committed quantity" do
      inventory_item = create(
        :inventory_item,
        reserved_quantity: 5,
        committed_quantity: 1
      )

      expect { inventory_item.commit_reserved!(3) }
        .to change { inventory_item.reload.reserved_quantity }.from(5).to(2)
        .and change { inventory_item.reload.committed_quantity }.from(1).to(4)
    end

    it "does not allow reserved quantity to go negative" do
      inventory_item = create(
        :inventory_item,
        reserved_quantity: 2,
        committed_quantity: 1
      )

      expect { inventory_item.commit_reserved!(3) }.to raise_error(ArgumentError)
      expect(inventory_item.reload.reserved_quantity).to eq(2)
      expect(inventory_item.committed_quantity).to eq(1)
    end
  end
end
