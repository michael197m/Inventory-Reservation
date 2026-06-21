require "rails_helper"

RSpec.describe "Reservation browser flows", type: :system do
  let!(:shop) { create(:shop, name: "Demo Shop") }
  let!(:product) { create(:product, shop:, name: "Ruby Hoodie") }
  let!(:variant) do
    create(
      :variant,
      product:,
      name: "Ruby Hoodie - Small",
      sku: "RUBY-HOODIE-S"
    )
  end
  let!(:location) { create(:location, name: "Ottawa Warehouse") }
  let!(:inventory_item) do
    create(
      :inventory_item,
      variant:,
      location:,
      available_quantity: 5
    )
  end

  it "creates and commits a reservation" do
    visit root_path

    click_link "Inventory"
    expect(page).to have_text(variant.name)
    expect(page).to have_text(location.name)

    click_link "New Reservation"
    create_reservation(idempotency_key: "system-commit-123")

    expect(page).to have_selector("dd", text: Reservation::RESERVED, exact_text: true)

    click_button "Commit"

    expect(page).to have_text("Reservation committed")
    expect(page).to have_selector("dd", text: Reservation::COMMITTED, exact_text: true)

    click_link "Inventory"

    cells = find("tbody tr", text: variant.name).all("td").map(&:text)
    expect(cells[4]).to eq("0")
    expect(cells[5]).to eq("1")
    expect(cells[6]).to eq("4")
  end

  it "creates and cancels a reservation" do
    visit new_reservation_path
    create_reservation(idempotency_key: "system-cancel-123")

    expect(page).to have_selector("dd", text: Reservation::RESERVED, exact_text: true)

    click_button "Cancel"

    expect(page).to have_text("Reservation cancelled")
    expect(page).to have_selector("dd", text: Reservation::CANCELLED, exact_text: true)

    click_link "Inventory"

    cells = find("tbody tr", text: variant.name).all("td").map(&:text)
    expect(cells[4]).to eq("0")
    expect(cells[5]).to eq("0")
    expect(cells[6]).to eq("5")
  end

  private

  def create_reservation(idempotency_key:)
    select shop.name, from: "Shop"
    select variant.name, from: "Variant"
    select location.name, from: "Location"
    fill_in "Quantity", with: 1
    fill_in "Idempotency key", with: idempotency_key
    click_button "Create Reservation"
  end
end
