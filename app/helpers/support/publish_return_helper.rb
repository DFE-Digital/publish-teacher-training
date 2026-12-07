# frozen_string_literal: true

module Support
  module PublishReturnHelper
    # Query params for Support → Publish links that should return here afterwards.
    # State goes under support_return so it cannot collide with Publish params.
    #
    # Pass back_to only when Back and Cancel must go to a different Support page
    # from the one the flow goes to when it succeeds.
    def publish_return_to_support_params(back_to: nil, **state)
      support_return = { back_to:, **state }.compact_blank
      { return_to: "support", support_return: }.compact_blank
    end
  end
end
