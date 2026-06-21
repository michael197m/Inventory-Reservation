class ReservationsController < ApplicationController
  DEFAULT_LIMIT = 25
  MAX_LIMIT = 100

  before_action :set_reservation, only: [ :show ]

  def index
    @limit = normalized_limit
    @offset = normalized_offset
    @status_filter = params[:status] if Reservation::STATUSES.include?(params[:status])
    @reservations = filtered_reservations
      .includes(:shop, :variant, :location)
      .order(created_at: :desc)
      .limit(@limit)
      .offset(@offset)
    @pagination_params = active_filter_params.merge(limit: @limit)

    respond_to do |format|
      format.html
      format.json do
        render json: {
          reservations: @reservations.map { |reservation| reservation_json(reservation) },
          pagination: {
            limit: @limit,
            offset: @offset,
            count: @reservations.size
          }
        }
      end
    end
  end

  def new
    @reservation = Reservation.new(idempotency_key: SecureRandom.uuid)
    load_form_options
  end

  def create
    result = Inventory::Reserve.call(
      shop_id: reservation_params[:shop_id],
      variant_id: reservation_params[:variant_id],
      location_id: reservation_params[:location_id],
      quantity: reservation_params[:quantity].to_i,
      idempotency_key:
    )

    respond_to do |format|
      if result.success?
        format.html do
          redirect_to result.data, notice: "Reservation created successfully."
        end
        format.json do
          status = result.data.previously_new_record? ? :created : :ok
          render json: { reservation: reservation_json(result.data) }, status:
        end
      else
        format.html { redirect_to new_reservation_path, alert: result.error }
        format.json do
          render_error(result.error, status: inventory_error_status(result.error))
        end
      end
    end
  end

  def show
    @audit_logs = @reservation.audit_logs

    respond_to do |format|
      format.html
      format.json { render json: { reservation: reservation_json(@reservation) } }
    end
  end

  def commit
    result = Inventory::CommitReservation.call(reservation_id: params[:id])
    respond_to_transition(result, notice: "Reservation committed")
  end

  def cancel
    result = Inventory::CancelReservation.call(reservation_id: params[:id])
    respond_to_transition(result, notice: "Reservation cancelled")
  end

  private

  def set_reservation
    @reservation = Reservation.find_by(id: params[:id])
    return if @reservation

    if request.format.json?
      render_error(
        Inventory::Errors::RESERVATION_NOT_FOUND,
        status: :not_found
      )
    else
      raise ActiveRecord::RecordNotFound, "Reservation not found"
    end
  end

  def load_form_options
    @shops = Shop.order(:name)
    @variants = Variant.order(:name)
    @locations = Location.order(:name)
  end

  def reservation_params
    params.expect(
      reservation: [ :shop_id, :variant_id, :location_id, :quantity, :idempotency_key ]
    )
  end

  def idempotency_key
    reservation_params[:idempotency_key].presence ||
      request.headers["Idempotency-Key"].presence
  end

  def filtered_reservations
    scope = Reservation.all
    scope = scope.where(status: @status_filter) if @status_filter
    scope = scope.where(shop_id: params[:shop_id]) if params[:shop_id].present?
    scope = scope.where(variant_id: params[:variant_id]) if params[:variant_id].present?
    scope = scope.where(location_id: params[:location_id]) if params[:location_id].present?
    scope
  end

  def normalized_limit
    value = Integer(params[:limit], exception: false)
    return DEFAULT_LIMIT unless value&.positive?

    [ value, MAX_LIMIT ].min
  end

  def normalized_offset
    value = Integer(params[:offset], exception: false)
    value && value >= 0 ? value : 0
  end

  def active_filter_params
    {
      status: @status_filter,
      shop_id: params[:shop_id].presence,
      variant_id: params[:variant_id].presence,
      location_id: params[:location_id].presence
    }.compact
  end

  def respond_to_transition(result, notice:)
    respond_to do |format|
      if result.success?
        format.html { redirect_to reservation_path(result.data), notice: }
        format.json { render json: { reservation: reservation_json(result.data) } }
      else
        format.html { redirect_to transition_failure_path(result), alert: result.error }
        format.json do
          render_error(result.error, status: inventory_error_status(result.error))
        end
      end
    end
  end

  def transition_failure_path(result)
    return reservations_path if result.error == Inventory::Errors::RESERVATION_NOT_FOUND

    reservation_path(params[:id])
  end

  def reservation_json(reservation)
    reservation.as_json(
      only: [
        :id,
        :shop_id,
        :variant_id,
        :location_id,
        :quantity,
        :status,
        :idempotency_key,
        :expires_at
      ]
    )
  end
end
