class InventoryItemsController < ApplicationController
  before_action :set_inventory_item, only: [ :edit, :update ]

  def index
    @inventory_items = InventoryItem.includes(:variant, :location).order(:id)
  end

  def edit
  end

  def update
    if @inventory_item.update(inventory_item_params)
      redirect_to inventory_items_path, notice: "Inventory updated"
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_inventory_item
    @inventory_item = InventoryItem.includes(:variant, :location).find(params[:id])
  end

  def inventory_item_params
    params.expect(inventory_item: [ :available_quantity ])
  end
end
