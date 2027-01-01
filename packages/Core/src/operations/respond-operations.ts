import { BaseRemotableOperation } from '@memberjunction/core';
import { RegisterClass } from '@memberjunction/global';
import type { AssignmentResponseAction, ResponseOutcome } from '../types.js';

export interface RespondToReferralInput {
  ReferralAssignmentID: string;
  Action: AssignmentResponseAction;
  Notes?: string;
  DeclineReason?: string;
  /**
   * Optional explicit conflict-check attestation. When `false` on `Accept`,
   * the server rejects acceptance; when `true`, the attestation is recorded.
   */
  ConflictCheckAttested?: boolean;
}

/**
 * Client-safe declaration of `Referrals.RespondToReferral`.
 *
 * Allows Angular components (such as `ReferralAssignmentCardComponent`) to invoke the
 * authoritative server-side `RespondToReferralOperation` via MemberJunction's
 * `BaseRemotableOperation` transport without importing server-only `@mj-biz-apps/referrals-actions`.
 */
@RegisterClass(BaseRemotableOperation, 'Referrals.RespondToReferral')
export class RespondToReferralOperationBase extends BaseRemotableOperation<
  RespondToReferralInput,
  ResponseOutcome
> {
  public readonly OperationKey = 'Referrals.RespondToReferral';
  public readonly ExposeAsAgentTool = true;
  public readonly ExposeAsMCPTool = true;
  public readonly ToolDescription =
    'Records a professional Accept, Decline, or ConflictReject response and advances the cascade if needed.';
}
