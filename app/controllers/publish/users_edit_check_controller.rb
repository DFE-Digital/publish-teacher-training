# frozen_string_literal: true

module Publish
  class UsersEditCheckController < ApplicationController
    def show
      @user_form = UserForm.new(current_user, user)
    end

    def update
      @user_form = UserForm.new(current_user, user)
      return unless @user_form.save!

      UserAssociationsService::Create.call(user: @user_form.model, provider:) if @user_form.model.providers.exclude?(provider)
      redirect_to publish_provider_recruitment_cycle_user_path(provider.provider_code, provider.recruitment_cycle_year, params[:user_id]), flash: { success: "User updated" }
    end

  private

    def user
      @user = provider.users.find(params[:user_id])
    end
  end
end
