class ApplicationController < ActionController::Base
  INVENTORY_ERROR_MESSAGES = {
    Inventory::Errors::INSUFFICIENT_INVENTORY =>
      "Not enough inventory is available for this reservation.",
    Inventory::Errors::INVENTORY_NOT_FOUND =>
      "Inventory could not be found for the selected variant and location.",
    Inventory::Errors::RESERVATION_NOT_FOUND =>
      "Reservation could not be found.",
    Inventory::Errors::RESERVATION_NOT_COMMITTABLE =>
      "This reservation cannot be committed.",
    Inventory::Errors::RESERVATION_NOT_CANCELLABLE =>
      "This reservation cannot be cancelled.",
    Inventory::Errors::INVENTORY_STATE_INVALID =>
      "Inventory is in an invalid state.",
    Inventory::Errors::INVALID_QUANTITY =>
      "Quantity must be greater than zero.",
    Inventory::Errors::IDEMPOTENCY_KEY_REQUIRED =>
      "Idempotency key is required."
  }.freeze

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private

  def render_error(code, status:)
    render json: {
      error: {
        code:,
        message: INVENTORY_ERROR_MESSAGES.fetch(code)
      }
    }, status:
  end

  def inventory_error_status(code)
    case code
    when Inventory::Errors::INVENTORY_NOT_FOUND,
         Inventory::Errors::RESERVATION_NOT_FOUND
      :not_found
    when Inventory::Errors::RESERVATION_NOT_COMMITTABLE,
         Inventory::Errors::RESERVATION_NOT_CANCELLABLE,
         Inventory::Errors::INVENTORY_STATE_INVALID
      :conflict
    else
      :unprocessable_content
    end
  end
end
