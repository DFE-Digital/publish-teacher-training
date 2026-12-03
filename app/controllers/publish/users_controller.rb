# frozen_string_literal: true

module Publish
  class UsersController < ApplicationController
    include ReturnToSupport
    include ReturnPaths::Users

    USERS_PER_PAGE = 20

    def index
      @sort = params[:sort] == "last_signed_in" ? "last_signed_in" : "name"
      users = @sort == "last_signed_in" ? provider.users.by_most_recent_sign_in : provider.users.in_name_order
      @pagy, @users = pagy(users, limit: USERS_PER_PAGE)
    end

    def show
      provider_user
    end

    def delete
      provider_user
    end

    def new
      @user_form = UserForm.new(current_user, user)
      @user_form.clear_stash
    end

    def edit
      @user_form = UserForm.new(current_user, provider_user)
      @user_form.clear_stash
    end

    def create
      @user_form = UserForm.new(current_user, user, params: user_params, provider:)
      if @user_form.stash
        redirect_to publish_provider_recruitment_cycle_check_user_path(provider.provider_code, provider.recruitment_cycle_year, **support_return_params)
      else
        render(:new)
      end
    end

    def update
      provider
      @user_form = UserForm.new(current_user, provider_user, params: user_params)
      if @user_form.stash
        redirect_to publish_provider_recruitment_cycle_user_edit_check_path(provider.provider_code, provider.recruitment_cycle_year, params[:id])
      else
        render(:edit)
      end
    end

    def destroy
      UserAssociationsService::Delete.call(user: provider_user, providers: provider)

      flash[:success] = if removing_yourself?
                          t(".removed_yourself", provider_name: provider.provider_name)
                        else
                          t(".removed_other", name: provider_user.full_name, provider_name: provider.provider_name)
                        end

      # completion_path is the Support list (or Publish index). Self-remove without
      # Support goes to Publish root; back_to is only for Cancel/Back.
      redirect_to(
        if removing_yourself? && !returning_to_support?
          publish_root_path
        else
          completion_path
        end,
      )
    end

  private

    def user
      User.find_or_initialize_by(email: params.dig(:publish_user_form, :email)&.downcase)
    end

    def user_params
      params.expect(publish_user_form: %i[first_name last_name email]).except(:code, :authenticity_token)
    end

    def provider_user
      @provider_user ||= provider.users.find(params[:id])
    end

    def removing_yourself?
      provider_user == current_user
    end
    helper_method :removing_yourself?

    def user_delete_path_with_return
      delete_publish_provider_recruitment_cycle_user_path(
        provider.provider_code,
        provider.recruitment_cycle_year,
        provider_user,
        **support_return_params,
      )
    end
    helper_method :user_delete_path_with_return

    def user_delete_return_path
      returning_to_support? ? back_path : publish_provider_recruitment_cycle_user_path(provider.provider_code, provider.recruitment_cycle_year, provider_user)
    end
    helper_method :user_delete_return_path
  end
end
