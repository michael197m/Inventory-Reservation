require "rails_helper"

RSpec.describe "Reservations", type: :request do
  describe "GET /reservations" do
    it "returns a successful response" do
      create(:reservation)

      get reservations_path

      expect(response).to have_http_status(:success)
    end

    it "renders the status filter and current filter" do
      get reservations_path, params: { status: Reservation::RESERVED }

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Filter by status")
      expect(response.body).to include("Current status:")
      expect(response.body).to include("Reserved")
    end
  end

  describe "GET /reservations/new" do
    it "returns a successful response with the reservation form" do
      create(:shop)
      create(:variant)
      create(:location)

      get new_reservation_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("reservation[shop_id]")
      expect(response.body).to include("reservation[variant_id]")
      expect(response.body).to include("reservation[location_id]")
      expect(response.body).to include("reservation[quantity]")
      expect(response.body).to include("reservation[idempotency_key]")
    end
  end

  describe "POST /reservations" do
    let(:inventory_item) do
      create(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 1,
        committed_quantity: 2
      )
    end
    let(:shop) { inventory_item.variant.product.shop }
    let(:valid_params) do
      {
        reservation: {
          shop_id: shop.id,
          variant_id: inventory_item.variant_id,
          location_id: inventory_item.location_id,
          quantity: 3,
          idempotency_key: "web-reservation-123"
        }
      }
    end

    it "creates a reservation and redirects to its show page" do
      expect do
        post reservations_path, params: valid_params
      end.to change(Reservation, :count).by(1)

      expect(response).to redirect_to(reservation_path(Reservation.last))
    end

    it "increments inventory reserved quantity" do
      expect do
        post reservations_path, params: valid_params
      end.to change { inventory_item.reload.reserved_quantity }.from(1).to(4)
    end

    it "redirects with an alert when inventory is insufficient" do
      invalid_params = valid_params.deep_dup
      invalid_params[:reservation][:quantity] = 8

      expect do
        post reservations_path, params: invalid_params
      end.not_to change(Reservation, :count)

      expect(response).to redirect_to(new_reservation_path)
      expect(flash[:alert]).to eq(Inventory::Errors::INSUFFICIENT_INVENTORY)
    end
  end

  describe "GET /reservations/:id" do
    it "returns a successful response with reservation details" do
      reservation = create(
        :reservation,
        idempotency_key: "show-reservation-123",
        quantity: 4
      )

      get reservation_path(reservation)

      expect(response).to have_http_status(:success)
      expect(response.body).to include(reservation.shop.name)
      expect(response.body).to include(reservation.variant.name)
      expect(response.body).to include(reservation.location.name)
      expect(response.body).to include("show-reservation-123")
      expect(response.body).to include("4")
    end

    it "displays commit and cancel buttons for a reserved reservation" do
      reservation = create(:reservation, status: "reserved")

      get reservation_path(reservation)

      expect(response.body).to include(commit_reservation_path(reservation))
      expect(response.body).to include(cancel_reservation_path(reservation))
    end

    it "does not display commit or cancel buttons for finalized reservations" do
      %w[committed cancelled expired].each do |status|
        reservation = create(:reservation, status:)

        get reservation_path(reservation)

        expect(response.body).not_to include(commit_reservation_path(reservation))
        expect(response.body).not_to include(cancel_reservation_path(reservation))
      end
    end

    it "displays audit logs newest first" do
      reservation = create(:reservation)
      older_log = create(
        :reservation_audit_log,
        reservation:,
        event: ReservationAuditLog::RESERVATION_CREATED,
        created_at: 2.minutes.ago
      )
      newer_log = create(
        :reservation_audit_log,
        reservation:,
        event: ReservationAuditLog::RESERVATION_COMMITTED,
        previous_status: Reservation::RESERVED,
        new_status: Reservation::COMMITTED,
        created_at: 1.minute.ago
      )

      get reservation_path(reservation)

      expect(response.body).to include("Audit Log")
      expect(response.body.index(newer_log.event))
        .to be < response.body.index(older_log.event)
    end
  end

  describe "POST /reservations/:id/commit" do
    let(:inventory_item) do
      create(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 4,
        committed_quantity: 1
      )
    end
    let(:reservation) do
      create(
        :reservation,
        shop: inventory_item.variant.product.shop,
        variant: inventory_item.variant,
        location: inventory_item.location,
        quantity: 3,
        status: "reserved"
      )
    end

    it "commits a reserved reservation and updates inventory quantities" do
      post commit_reservation_path(reservation)

      expect(response).to redirect_to(reservation_path(reservation))
      expect(flash[:notice]).to eq("Reservation committed")
      expect(reservation.reload.status).to eq("committed")
      expect(inventory_item.reload.reserved_quantity).to eq(1)
      expect(inventory_item.committed_quantity).to eq(4)
    end

    it "is successful and idempotent for an already committed reservation" do
      post commit_reservation_path(reservation)

      expect do
        post commit_reservation_path(reservation)
      end.not_to change { inventory_item.reload.committed_quantity }

      expect(response).to redirect_to(reservation_path(reservation))
      expect(flash[:notice]).to eq("Reservation committed")
    end

    it "redirects to reservations when the reservation does not exist" do
      post commit_reservation_path(0)

      expect(response).to redirect_to(reservations_path)
      expect(flash[:alert]).to eq(Inventory::Errors::RESERVATION_NOT_FOUND)
    end
  end

  describe "POST /reservations/:id/cancel" do
    let(:inventory_item) do
      create(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 4,
        committed_quantity: 1
      )
    end
    let(:reservation) do
      create(
        :reservation,
        shop: inventory_item.variant.product.shop,
        variant: inventory_item.variant,
        location: inventory_item.location,
        quantity: 3,
        status: "reserved"
      )
    end

    it "cancels a reserved reservation and updates inventory quantities" do
      post cancel_reservation_path(reservation)

      expect(response).to redirect_to(reservation_path(reservation))
      expect(flash[:notice]).to eq("Reservation cancelled")
      expect(reservation.reload.status).to eq("cancelled")
      expect(inventory_item.reload.reserved_quantity).to eq(1)
      expect(inventory_item.committed_quantity).to eq(1)
    end

    it "does not cancel a committed reservation and redirects with an alert" do
      reservation.update!(status: "committed")

      expect do
        post cancel_reservation_path(reservation)
      end.not_to change { inventory_item.reload.reserved_quantity }

      expect(response).to redirect_to(reservation_path(reservation))
      expect(flash[:alert]).to eq(Inventory::Errors::RESERVATION_NOT_CANCELLABLE)
      expect(reservation.reload.status).to eq("committed")
    end

    it "redirects to reservations when the reservation does not exist" do
      post cancel_reservation_path(0)

      expect(response).to redirect_to(reservations_path)
      expect(flash[:alert]).to eq(Inventory::Errors::RESERVATION_NOT_FOUND)
    end
  end

  describe "JSON API" do
    let(:inventory_item) do
      create(
        :inventory_item,
        available_quantity: 10,
        reserved_quantity: 1,
        committed_quantity: 0
      )
    end
    let(:shop) { inventory_item.variant.product.shop }
    let(:json_params) do
      {
        reservation: {
          shop_id: shop.id,
          variant_id: inventory_item.variant_id,
          location_id: inventory_item.location_id,
          quantity: 2,
          idempotency_key: "checkout-abc-123"
        }
      }
    end

    def response_json
      response.parsed_body
    end

    def expect_json_error(code, message)
      expect(response_json).to eq(
        "error" => {
          "code" => code,
          "message" => message
        }
      )
    end

    it "creates a reservation with the idempotency key in the body" do
      post reservations_path, params: json_params, as: :json

      expect(response).to have_http_status(:created)
      expect(response_json["reservation"]).to include(
        "shop_id" => shop.id,
        "variant_id" => inventory_item.variant_id,
        "location_id" => inventory_item.location_id,
        "quantity" => 2,
        "status" => "reserved",
        "idempotency_key" => "checkout-abc-123"
      )
      expect(response_json.dig("reservation", "expires_at")).to be_present
    end

    it "creates a reservation with the idempotency key in the header" do
      json_params[:reservation].delete(:idempotency_key)

      post reservations_path,
           params: json_params,
           headers: { "Idempotency-Key" => "header-checkout-123" },
           as: :json

      expect(response).to have_http_status(:created)
      expect(response_json.dig("reservation", "idempotency_key"))
        .to eq("header-checkout-123")
    end

    it "prefers the body idempotency key when both body and header are present" do
      post reservations_path,
           params: json_params,
           headers: { "Idempotency-Key" => "ignored-header-key" },
           as: :json

      expect(response).to have_http_status(:created)
      expect(response_json.dig("reservation", "idempotency_key"))
        .to eq("checkout-abc-123")
    end

    it "returns an error when inventory is insufficient" do
      json_params[:reservation][:quantity] = 10

      post reservations_path, params: json_params, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect_json_error(
        Inventory::Errors::INSUFFICIENT_INVENTORY,
        "Not enough inventory is available for this reservation."
      )
    end

    it "returns not found when inventory does not exist" do
      json_params[:reservation][:location_id] = create(:location).id

      post reservations_path, params: json_params, as: :json

      expect(response).to have_http_status(:not_found)
      expect_json_error(
        Inventory::Errors::INVENTORY_NOT_FOUND,
        "Inventory could not be found for the selected variant and location."
      )
    end

    it "returns an error for an invalid quantity" do
      json_params[:reservation][:quantity] = 0

      post reservations_path, params: json_params, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect_json_error(
        Inventory::Errors::INVALID_QUANTITY,
        "Quantity must be greater than zero."
      )
    end

    it "returns an error when the idempotency key is missing" do
      json_params[:reservation].delete(:idempotency_key)

      post reservations_path, params: json_params, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect_json_error(
        Inventory::Errors::IDEMPOTENCY_KEY_REQUIRED,
        "Idempotency key is required."
      )
    end

    it "returns the same reservation for a duplicate idempotency key without reserving twice" do
      post reservations_path, params: json_params, as: :json
      reservation_id = response_json.dig("reservation", "id")

      expect do
        post reservations_path, params: json_params, as: :json
      end.not_to change { inventory_item.reload.reserved_quantity }

      expect(response).to have_http_status(:ok)
      expect(response_json.dig("reservation", "id")).to eq(reservation_id)
    end

    it "returns the same reservation for a duplicate header idempotency key without reserving twice" do
      json_params[:reservation].delete(:idempotency_key)
      headers = { "Idempotency-Key" => "duplicate-header-key" }

      post reservations_path, params: json_params, headers:, as: :json
      reservation_id = response_json.dig("reservation", "id")

      expect do
        post reservations_path, params: json_params, headers:, as: :json
      end.not_to change { inventory_item.reload.reserved_quantity }

      expect(response).to have_http_status(:ok)
      expect(response_json.dig("reservation", "id")).to eq(reservation_id)
    end

    it "returns a list of reservations" do
      reservation = create(:reservation)

      get reservations_path, as: :json

      expect(response).to have_http_status(:success)
      expect(response_json["reservations"]).to be_an(Array)
      expect(response_json["reservations"].pluck("id")).to include(reservation.id)
    end

    it "filters reservations by status" do
      reserved = create(:reservation, status: Reservation::RESERVED)
      create(:reservation, status: Reservation::COMMITTED)

      get reservations_path,
          params: { status: Reservation::RESERVED },
          as: :json

      expect(response).to have_http_status(:success)
      expect(response_json["reservations"].pluck("id")).to eq([ reserved.id ])
    end

    it "ignores an invalid status filter" do
      reserved = create(:reservation, status: Reservation::RESERVED)
      committed = create(:reservation, status: Reservation::COMMITTED)

      get reservations_path, params: { status: "unknown" }, as: :json

      expect(response).to have_http_status(:success)
      expect(response_json["reservations"].pluck("id"))
        .to contain_exactly(reserved.id, committed.id)
    end

    it "returns pagination metadata" do
      create_list(:reservation, 3)

      get reservations_path,
          params: { limit: 2, offset: 1 },
          as: :json

      expect(response_json["pagination"]).to eq(
        "limit" => 2,
        "offset" => 1,
        "count" => 2
      )
    end

    it "defaults the limit to 25" do
      create_list(:reservation, 26)

      get reservations_path, as: :json

      expect(response_json["pagination"]).to include(
        "limit" => 25,
        "offset" => 0,
        "count" => 25
      )
      expect(response_json["reservations"].count).to eq(25)
    end

    it "caps the limit at 100" do
      get reservations_path, params: { limit: 500 }, as: :json

      expect(response_json.dig("pagination", "limit")).to eq(100)
    end

    it "applies the offset after ordering by most recent" do
      oldest = create(:reservation, created_at: 3.minutes.ago)
      middle = create(:reservation, created_at: 2.minutes.ago)
      newest = create(:reservation, created_at: 1.minute.ago)

      get reservations_path,
          params: { limit: 1, offset: 1 },
          as: :json

      expect(response_json["reservations"].pluck("id")).to eq([ middle.id ])
      expect(response_json["reservations"].pluck("id")).not_to include(oldest.id, newest.id)
    end

    it "returns one reservation" do
      reservation = create(:reservation, idempotency_key: "api-show-123")

      get reservation_path(reservation), as: :json

      expect(response).to have_http_status(:success)
      expect(response_json["reservation"]).to include(
        "id" => reservation.id,
        "idempotency_key" => "api-show-123"
      )
    end

    it "returns a structured error when a reservation does not exist" do
      get reservation_path(0), as: :json

      expect(response).to have_http_status(:not_found)
      expect_json_error(
        Inventory::Errors::RESERVATION_NOT_FOUND,
        "Reservation could not be found."
      )
    end

    it "commits a reservation" do
      reservation = create(
        :reservation,
        shop:,
        variant: inventory_item.variant,
        location: inventory_item.location,
        quantity: 1
      )

      post commit_reservation_path(reservation), as: :json

      expect(response).to have_http_status(:success)
      expect(response_json.dig("reservation", "status")).to eq("committed")
      expect(inventory_item.reload.reserved_quantity).to eq(0)
      expect(inventory_item.committed_quantity).to eq(1)
    end

    it "returns a conflict when a reservation cannot be committed" do
      reservation = create(
        :reservation,
        shop:,
        variant: inventory_item.variant,
        location: inventory_item.location,
        status: Reservation::CANCELLED
      )

      post commit_reservation_path(reservation), as: :json

      expect(response).to have_http_status(:conflict)
      expect_json_error(
        Inventory::Errors::RESERVATION_NOT_COMMITTABLE,
        "This reservation cannot be committed."
      )
    end

    it "returns not found when committing a missing reservation" do
      post commit_reservation_path(0), as: :json

      expect(response).to have_http_status(:not_found)
      expect_json_error(
        Inventory::Errors::RESERVATION_NOT_FOUND,
        "Reservation could not be found."
      )
    end

    it "returns a conflict when inventory state is invalid" do
      inventory_item.update!(reserved_quantity: 0)
      reservation = create(
        :reservation,
        shop:,
        variant: inventory_item.variant,
        location: inventory_item.location,
        quantity: 1
      )

      post commit_reservation_path(reservation), as: :json

      expect(response).to have_http_status(:conflict)
      expect_json_error(
        Inventory::Errors::INVENTORY_STATE_INVALID,
        "Inventory is in an invalid state."
      )
    end

    it "cancels a reservation" do
      reservation = create(
        :reservation,
        shop:,
        variant: inventory_item.variant,
        location: inventory_item.location,
        quantity: 1
      )

      post cancel_reservation_path(reservation), as: :json

      expect(response).to have_http_status(:success)
      expect(response_json.dig("reservation", "status")).to eq("cancelled")
      expect(inventory_item.reload.reserved_quantity).to eq(0)
      expect(inventory_item.committed_quantity).to eq(0)
    end

    it "returns a conflict when a reservation cannot be cancelled" do
      reservation = create(
        :reservation,
        shop:,
        variant: inventory_item.variant,
        location: inventory_item.location,
        status: Reservation::COMMITTED
      )

      post cancel_reservation_path(reservation), as: :json

      expect(response).to have_http_status(:conflict)
      expect_json_error(
        Inventory::Errors::RESERVATION_NOT_CANCELLABLE,
        "This reservation cannot be cancelled."
      )
    end
  end
end
