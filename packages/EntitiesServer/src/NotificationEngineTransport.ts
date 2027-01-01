import { UserInfo } from '@memberjunction/core';
import { RegisterClass } from '@memberjunction/global';
import { NotificationEngine, SendNotificationParams } from '@memberjunction/notifications';
import {
  BaseReferralsNotificationTransport,
  ReferralsNotificationSendResult,
  SendReferralsNotificationParams,
} from '@mj-biz-apps/referrals-core';

interface Edge10SendNotificationParams extends SendNotificationParams {
  priority?: SendReferralsNotificationParams['priority'];
  needsAction?: boolean;
  resourceEntityName?: string;
  sourceApplicationId?: string;
  allowFallbackEmail?: boolean;
}

/**
 * Server-side notification transport backed by `@memberjunction/notifications`'s
 * `NotificationEngine.Instance.SendNotification(...)`.
 *
 * Registered under `'NotificationEngine'` so `@mj-biz-apps/referrals-core` routes all
 * notifications through MemberJunction's Unified Inbox without pulling server-only
 * packages into browser bundles.
 */
@RegisterClass(BaseReferralsNotificationTransport, 'NotificationEngine')
export class NotificationEngineReferralsTransport extends BaseReferralsNotificationTransport {
  public override async SendNotification(
    params: SendReferralsNotificationParams,
    contextUser: UserInfo,
  ): Promise<ReferralsNotificationSendResult> {
    await NotificationEngine.Instance.Config(false, contextUser);
    const engineParams: Edge10SendNotificationParams = {
      userId: params.userId,
      typeNameOrId: params.typeNameOrId,
      title: params.title,
      message: params.message,
      resourceTypeId: params.resourceTypeId,
      resourceRecordId: params.resourceRecordId,
      resourceConfiguration: params.resourceConfiguration,
      templateData: params.templateData,
      forceDeliveryChannels: params.forceDeliveryChannels,
      allowedDeliveryChannels: params.allowedDeliveryChannels,
      priority: params.priority,
      needsAction: params.needsAction,
      resourceEntityName: params.resourceEntityName,
      sourceApplicationId: params.sourceApplicationId,
      allowFallbackEmail: params.allowFallbackEmail,
    };
    const result = await NotificationEngine.Instance.SendNotification(
      engineParams,
      contextUser,
    );
    return {
      success: result.success,
      inAppNotificationId: result.inAppNotificationId,
      emailSent: result.emailSent,
      smsSent: result.smsSent,
      errors: result.errors,
    };
  }
}
