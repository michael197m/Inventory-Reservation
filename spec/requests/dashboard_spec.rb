require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  describe "GET /" do
    it "returns a successful response with the app title" do
      get root_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Inventory Reservation")
      expect(response.body).to include("Dashboard")
      expect(response.body).to include("Inventory")
      expect(response.body).to include("Reservations")
      expect(response.body).to include("New Reservation")
    end
  end
end
