require "rails_helper"

RSpec.describe "Inventory items", type: :request do
  describe "GET /inventory_items" do
    it "returns inventory details" do
      inventory_item = create(
        :inventory_item,
        variant: create(:variant, name: "Ruby Hoodie - Small", sku: "RUBY-HOODIE-S"),
        location: create(:location, name: "Ottawa Warehouse"),
        available_quantity: 10,
        reserved_quantity: 3,
        committed_quantity: 2
      )

      get inventory_items_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(inventory_item.variant.name)
      expect(response.body).to include(inventory_item.location.name)
      expect(response.body).to include(inventory_item.remaining_quantity.to_s)
    end
  end

  describe "GET /inventory_items/:id/edit" do
    it "returns a successful response" do
      inventory_item = create(:inventory_item)

      get edit_inventory_item_path(inventory_item)

      expect(response).to have_http_status(:success)
      expect(response.body).to include("available_quantity")
    end
  end

  describe "PATCH /inventory_items/:id" do
    let(:inventory_item) do
      create(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 3,
        committed_quantity: 2
      )
    end

    it "updates available quantity" do
      patch inventory_item_path(inventory_item), params: {
        inventory_item: { available_quantity: 15 }
      }

      expect(response).to redirect_to(inventory_items_path)
      expect(inventory_item.reload.available_quantity).to eq(15)
    end

    it "does not allow reserved quantity to be updated" do
      patch inventory_item_path(inventory_item), params: {
        inventory_item: {
          available_quantity: 15,
          reserved_quantity: 99
        }
      }

      expect(inventory_item.reload.reserved_quantity).to eq(3)
    end

    it "does not allow committed quantity to be updated" do
      patch inventory_item_path(inventory_item), params: {
        inventory_item: {
          available_quantity: 15,
          committed_quantity: 99
        }
      }

      expect(inventory_item.reload.committed_quantity).to eq(2)
    end

    it "re-renders the edit form for an invalid available quantity" do
      patch inventory_item_path(inventory_item), params: {
        inventory_item: { available_quantity: -1 }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("must be greater than or equal to 0")
      expect(inventory_item.reload.available_quantity).to eq(10)
    end

    it "does not allow available quantity below allocated inventory" do
      patch inventory_item_path(inventory_item), params: {
        inventory_item: { available_quantity: 4 }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body)
        .to include("must cover reserved and committed quantities")
      expect(inventory_item.reload.available_quantity).to eq(10)
    end
  end
end
