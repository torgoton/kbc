module ProfilesHelper
  # Wires a form to save_status_controller.js.
  def save_status_data(**extra)
    {
      controller: "save-status",
      action: "input->save-status#dirty change->save-status#dirty turbo:submit-start->save-status#saving turbo:submit-end->save-status#done " \
              "turbo:before-fetch-response->save-status#check turbo:fetch-request-error->save-status#failed"
    }.merge(extra)
  end
end
