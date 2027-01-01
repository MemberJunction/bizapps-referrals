import { CommonModule } from '@angular/common';
import {
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  Component,
  EventEmitter,
  Input,
  OnChanges,
  Output,
  SimpleChanges,
  inject,
} from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MJGlobal } from '@memberjunction/global';
import * as MjNgNotifications from '@memberjunction/ng-notifications';
import { MJButtonDirective } from '@memberjunction/ng-ui-components';
import {
  NotificationCardModel,
  NotificationFeedRecord,
  NotificationNavigationIntent,
  NotificationResolvedBanner,
  REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
  ReferralAssignmentCardDriver,
  RespondToReferralInput,
  RespondToReferralOperationBase,
  ResponseOutcome,
} from '@mj-biz-apps/referrals-core';

export interface NotificationReadChangeEvent {
  NotificationID: string;
  Unread: boolean;
}

export interface NotificationActionCompletedEvent {
  NotificationID: string;
  ActionKey?: string;
  Outcome?: string;
}

export type ReferralAssignmentResponseExecutor = (
  input: RespondToReferralInput,
) => Promise<ResponseOutcome>;

/**
 * Local base token matching Edge 10 `@memberjunction/ng-notifications`
 * `BaseNotificationCardComponent` so hosts can resolve `ReferralAssignmentCardComponent`
 * both pre-Edge-10 and on Edge 10+.
 */
export abstract class ReferralsNotificationCardBase {
  public abstract Notification: NotificationFeedRecord;
  public abstract ResolvedBanner: NotificationResolvedBanner | null;
  public abstract Busy: boolean;
  public abstract Navigate: EventEmitter<NotificationNavigationIntent>;
  public abstract MarkReadChange: EventEmitter<NotificationReadChangeEvent>;
  public abstract MarkDone: EventEmitter<{ NotificationID: string }>;
  public abstract ActionCompleted: EventEmitter<NotificationActionCompletedEvent>;
}

/**
 * Custom Unified Inbox notification card for `Referrals: Assignment Offered`.
 *
 * Implements the Edge 10 `BaseNotificationCardComponent` contract with inline
 * **Accept** (gated by explicit conflict-check attestation) and **Decline**
 * (with optional reason and conflict-of-interest flag) actions wired to the
 * authoritative server-side `Referrals.RespondToReferral` operation.
 */
@Component({
  standalone: true,
  selector: 'mj-referrals-assignment-notification-card',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CommonModule, FormsModule, MJButtonDirective],
  template: `
    @if (CardModel; as model) {
      <article
        class="referral-card"
        [class.referral-card--unread]="Notification.Unread"
        [class.referral-card--resolved]="IsResolved"
        [attr.aria-busy]="IsDisabled"
      >
        <header class="card-header">
          <div class="card-icon" aria-hidden="true">
            <i class="fa-solid" [ngClass]="model.Icon"></i>
          </div>
          <div class="card-heading">
            <div class="card-title-row">
              <h4 class="card-title">{{ model.Title }}</h4>
              @if (model.Subtitle) {
                <span class="card-subtitle">{{ model.Subtitle }}</span>
              }
            </div>
            @if (model.Badges.length > 0) {
              <div class="card-badges">
                @for (badge of model.Badges; track badge.Label) {
                  <span class="badge" [attr.data-tone]="badge.Tone ?? 'neutral'">
                    {{ badge.Label }}
                  </span>
                }
              </div>
            }
          </div>
          <div class="card-header-actions">
            <button
              type="button"
              mjButton
              Variant="flat"
              Size="sm"
              [disabled]="Busy || IsSubmitting"
              [AriaLabel]="Notification.Unread ? 'Mark notification as read' : 'Mark notification as unread'"
              (click)="OnToggleRead()"
            >
              {{ Notification.Unread ? 'Mark read' : 'Mark unread' }}
            </button>
            @if (!IsResolved) {
              <button
                type="button"
                mjButton
                Variant="flat"
                Size="sm"
                [disabled]="IsDisabled"
                AriaLabel="Mark notification done"
                (click)="OnMarkDone()"
              >
                Mark done
              </button>
            }
          </div>
        </header>

        <p class="card-body">{{ model.Body }}</p>

        @if (model.MetadataRows.length > 0) {
          <dl class="meta-grid">
            @for (row of model.MetadataRows; track row.Label) {
              <div class="meta-row">
                <dt>{{ row.Label }}</dt>
                <dd>{{ row.Value }}</dd>
              </div>
            }
          </dl>
        }

        @if (EffectiveResolvedBanner; as banner) {
          <div class="resolved-banner" [attr.data-tone]="banner.Tone ?? 'success'" role="status">
            <strong>{{ banner.Label }}</strong>
            @if (banner.Detail) {
              <span> — {{ banner.Detail }}</span>
            }
          </div>
        } @else {
          <div class="conflict-attestation">
            <label class="attestation-label">
              <input
                type="checkbox"
                [(ngModel)]="ConflictCheckAttested"
                [disabled]="IsDisabled"
                aria-label="Confirm conflict check completed"
              />
              <span>
                I confirm I have reviewed the client and conflict-check parties and have no conflict of interest.
              </span>
            </label>
          </div>

          @if (ShowDeclineForm) {
            <div class="decline-panel">
              <label class="decline-field">
                <span>Decline reason (optional)</span>
                <textarea
                  rows="2"
                  [(ngModel)]="DeclineReason"
                  [disabled]="IsDisabled"
                  placeholder="Optional reason for declining or conflict details..."
                ></textarea>
              </label>
              <label class="attestation-label">
                <input
                  type="checkbox"
                  [(ngModel)]="FlagAsConflict"
                  [disabled]="IsDisabled"
                  aria-label="Flag as conflict of interest"
                />
                <span>Flag as conflict of interest</span>
              </label>
              <div class="card-actions">
                <button
                  type="button"
                  mjButton
                  Variant="danger"
                  Size="sm"
                  [disabled]="IsDisabled"
                  (click)="OnConfirmDecline()"
                >
                  {{ IsSubmitting ? 'Submitting...' : (FlagAsConflict ? 'Confirm Conflict' : 'Confirm Decline') }}
                </button>
                <button
                  type="button"
                  mjButton
                  Variant="outline"
                  Size="sm"
                  [disabled]="IsDisabled"
                  (click)="OnCancelDecline()"
                >
                  Cancel
                </button>
              </div>
            </div>
          } @else {
            <div class="card-actions">
              <button
                type="button"
                mjButton
                Variant="primary"
                Size="sm"
                [disabled]="IsDisabled || !ConflictCheckAttested"
                (click)="OnAccept()"
              >
                {{ IsSubmitting ? 'Submitting...' : 'Accept' }}
              </button>
              <button
                type="button"
                mjButton
                Variant="danger"
                Size="sm"
                [disabled]="IsDisabled"
                (click)="OnOpenDecline()"
              >
                Decline
              </button>
              <button
                type="button"
                mjButton
                Variant="outline"
                Size="sm"
                [disabled]="IsDisabled"
                (click)="OnOpenTarget()"
              >
                View Details
              </button>
            </div>
          }
        }

        @if (IsResolved) {
          <div class="card-actions card-actions--resolved">
            <button
              type="button"
              mjButton
              Variant="outline"
              Size="sm"
              [disabled]="Busy"
              (click)="OnOpenTarget()"
            >
              View Details
            </button>
          </div>
        }

        @if (ErrorMessage) {
          <div class="error-banner" role="alert">{{ ErrorMessage }}</div>
        }
      </article>
    }
  `,
  styles: [`
    .referral-card {
      background: var(--mj-bg-surface-card, var(--mj-bg-surface));
      border: 1px solid var(--mj-border-default);
      border-left: 4px solid var(--mj-brand-primary);
      border-radius: var(--mj-radius-md, 8px);
      padding: 0.9rem 1rem;
      display: flex;
      flex-direction: column;
      gap: 0.65rem;
      color: var(--mj-text-primary);
    }
    .referral-card--unread {
      background: var(--mj-bg-surface-elevated, var(--mj-bg-surface));
    }
    .referral-card--resolved {
      opacity: 0.9;
    }
    .card-header {
      display: flex;
      align-items: flex-start;
      gap: 0.7rem;
    }
    .card-icon {
      width: 2rem;
      height: 2rem;
      border-radius: 50%;
      display: inline-flex;
      align-items: center;
      justify-content: center;
      background: var(--mj-brand-primary);
      color: var(--mj-bg-surface);
      flex-shrink: 0;
      font-size: 0.85rem;
    }
    .card-header-actions {
      display: flex;
      gap: 0.25rem;
      flex-shrink: 0;
    }
    .card-heading {
      flex: 1;
      min-width: 0;
      display: flex;
      flex-direction: column;
      gap: 0.35rem;
    }
    .card-title-row {
      display: flex;
      flex-wrap: wrap;
      align-items: baseline;
      gap: 0.45rem;
    }
    .card-title {
      margin: 0;
      font-size: 0.95rem;
      font-weight: 700;
      color: var(--mj-text-primary);
    }
    .card-subtitle {
      font-size: 0.76rem;
      color: var(--mj-text-secondary);
      font-weight: 600;
    }
    .card-badges {
      display: flex;
      flex-wrap: wrap;
      gap: 0.3rem;
    }
    .badge {
      display: inline-flex;
      align-items: center;
      padding: 0.12rem 0.5rem;
      border-radius: 999px;
      font-size: 0.72rem;
      font-weight: 600;
      background: var(--mj-bg-surface-sunken, var(--mj-bg-surface));
      color: var(--mj-text-secondary);
      border: 1px solid var(--mj-border-default);
    }
    .badge[data-tone="info"] {
      background: var(--mj-status-info-bg);
      color: var(--mj-status-info-text);
    }
    .badge[data-tone="success"] {
      background: var(--mj-status-success-bg);
      color: var(--mj-status-success-text);
    }
    .badge[data-tone="warning"] {
      background: var(--mj-status-warning-bg);
      color: var(--mj-status-warning-text);
    }
    .badge[data-tone="danger"] {
      background: var(--mj-status-error-bg);
      color: var(--mj-status-error-text);
    }
    .card-body {
      margin: 0;
      font-size: 0.85rem;
      line-height: 1.4;
      color: var(--mj-text-primary);
    }
    .meta-grid {
      margin: 0;
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
      gap: 0.4rem 0.8rem;
      padding: 0.55rem 0.7rem;
      border-radius: var(--mj-radius-sm, 6px);
      background: var(--mj-bg-surface);
      border: 1px solid var(--mj-border-default);
    }
    .meta-row {
      display: flex;
      flex-direction: column;
      gap: 0.1rem;
    }
    .meta-row dt {
      font-size: 0.7rem;
      text-transform: uppercase;
      letter-spacing: 0.03em;
      color: var(--mj-text-secondary);
      font-weight: 600;
    }
    .meta-row dd {
      margin: 0;
      font-size: 0.82rem;
      color: var(--mj-text-primary);
      word-break: break-word;
    }
    .conflict-attestation {
      padding: 0.5rem 0.65rem;
      border-radius: var(--mj-radius-sm, 6px);
      background: var(--mj-status-info-bg);
      color: var(--mj-status-info-text);
      font-size: 0.8rem;
    }
    .attestation-label {
      display: flex;
      align-items: flex-start;
      gap: 0.45rem;
      cursor: pointer;
    }
    .decline-panel {
      display: flex;
      flex-direction: column;
      gap: 0.5rem;
      padding: 0.6rem 0.7rem;
      border-radius: var(--mj-radius-sm, 6px);
      border: 1px solid var(--mj-border-default);
      background: var(--mj-bg-surface);
    }
    .decline-field {
      display: flex;
      flex-direction: column;
      gap: 0.25rem;
      font-size: 0.8rem;
      color: var(--mj-text-secondary);
    }
    .decline-field textarea {
      width: 100%;
      padding: 0.45rem 0.6rem;
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      background: var(--mj-bg-surface);
      color: var(--mj-text-primary);
      font-size: 0.82rem;
    }
    .card-actions {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem;
      align-items: center;
    }
    .resolved-banner {
      padding: 0.5rem 0.7rem;
      border-radius: var(--mj-radius-sm, 6px);
      font-size: 0.82rem;
      background: var(--mj-status-success-bg);
      color: var(--mj-status-success-text);
    }
    .resolved-banner[data-tone="warning"] {
      background: var(--mj-status-warning-bg);
      color: var(--mj-status-warning-text);
    }
    .error-banner {
      padding: 0.5rem 0.7rem;
      border-radius: var(--mj-radius-sm, 6px);
      font-size: 0.82rem;
      background: var(--mj-status-error-bg);
      color: var(--mj-status-error-text);
    }
  `],
})
export class ReferralAssignmentCardComponent
  extends ReferralsNotificationCardBase
  implements OnChanges
{
  private readonly cdr = inject(ChangeDetectorRef);
  private readonly driver = new ReferralAssignmentCardDriver();

  private _notification!: NotificationFeedRecord;
  private _resolvedBanner: NotificationResolvedBanner | null = null;
  private _busy = false;
  private lastNotificationId: string | null = null;

  @Input()
  public get Notification(): NotificationFeedRecord {
    return this._notification;
  }
  public set Notification(value: NotificationFeedRecord) {
    const prevId = this.lastNotificationId;
    const nextId = value?.ID ?? null;
    this._notification = value;
    this.lastNotificationId = nextId;
    if (prevId && nextId && prevId !== nextId) {
      this.ConflictCheckAttested = false;
      this.ShowDeclineForm = false;
      this.DeclineReason = '';
      this.FlagAsConflict = false;
      this.ErrorMessage = null;
      this.LocalResolvedBanner = null;
    }
    this.RebuildModel();
  }

  @Input()
  public get ResolvedBanner(): NotificationResolvedBanner | null {
    return this._resolvedBanner;
  }
  public set ResolvedBanner(value: NotificationResolvedBanner | null) {
    this._resolvedBanner = value;
    this.cdr.markForCheck();
  }

  @Input()
  public get Busy(): boolean {
    return this._busy;
  }
  public set Busy(value: boolean) {
    this._busy = value;
    this.cdr.markForCheck();
  }
  /** Optional custom executor override (useful for host wiring or tests). */
  @Input() public ExecuteResponse?: ReferralAssignmentResponseExecutor;

  @Output() public Navigate = new EventEmitter<NotificationNavigationIntent>();
  @Output() public MarkReadChange = new EventEmitter<NotificationReadChangeEvent>();
  @Output() public MarkDone = new EventEmitter<{ NotificationID: string }>();
  @Output() public ActionCompleted = new EventEmitter<NotificationActionCompletedEvent>();

  public CardModel: NotificationCardModel | null = null;
  public ConflictCheckAttested = false;
  public ShowDeclineForm = false;
  public DeclineReason = '';
  public FlagAsConflict = false;
  public IsSubmitting = false;
  public ErrorMessage: string | null = null;
  public LocalResolvedBanner: NotificationResolvedBanner | null = null;

  public get EffectiveResolvedBanner(): NotificationResolvedBanner | null {
    return this.ResolvedBanner ?? this.LocalResolvedBanner ?? this.CardModel?.ResolvedBanner ?? null;
  }

  public get IsResolved(): boolean {
    return Boolean(
      this.ResolvedBanner ||
        this.LocalResolvedBanner ||
        this.Notification?.ActionCompletedAt ||
        this.CardModel?.IsResolved,
    );
  }

  public get IsDisabled(): boolean {
    return this.Busy || this.IsSubmitting || this.IsResolved;
  }

  public ngOnChanges(changes: SimpleChanges): void {
    if (changes['Notification'] && this.Notification) {
      const prevId = changes['Notification'].previousValue?.ID as string | undefined;
      if (prevId && prevId !== this.Notification.ID) {
        this.ConflictCheckAttested = false;
        this.ShowDeclineForm = false;
        this.DeclineReason = '';
        this.FlagAsConflict = false;
        this.ErrorMessage = null;
        this.LocalResolvedBanner = null;
      }
      this.RebuildModel();
    }
  }

  public RebuildModel(): void {
    if (!this.Notification) {
      this.CardModel = null;
      return;
    }
    this.CardModel = this.driver.BuildCardModel(this.Notification);
    this.cdr.markForCheck();
  }

  public OnOpenDecline(): void {
    if (this.IsDisabled) return;
    this.ErrorMessage = null;
    this.ShowDeclineForm = true;
    this.cdr.markForCheck();
  }

  public OnCancelDecline(): void {
    this.ShowDeclineForm = false;
    this.DeclineReason = '';
    this.FlagAsConflict = false;
    this.ErrorMessage = null;
    this.cdr.markForCheck();
  }

  public async OnAccept(): Promise<void> {
    if (this.IsDisabled || !this.Notification) return;
    this.ErrorMessage = null;

    const resolved = this.driver.ResolveAction('accept', this.Notification, {
      conflictCheckAttested: this.ConflictCheckAttested,
    });
    if (!resolved.Handled || !resolved.OperationInput) {
      this.ErrorMessage =
        resolved.ValidationError ?? 'Unable to accept referral assignment.';
      this.cdr.markForCheck();
      return;
    }

    await this.ExecuteServerResponse(
      'accept',
      resolved.OperationInput as object as RespondToReferralInput,
      'Referral assignment accepted',
      Boolean(resolved.MarkDone),
      Boolean(resolved.MarkRead),
    );
  }

  public async OnConfirmDecline(): Promise<void> {
    if (this.IsDisabled || !this.Notification) return;
    this.ErrorMessage = null;

    const resolved = this.driver.ResolveAction('decline', this.Notification, {
      declineReason: this.DeclineReason.trim() || undefined,
      isConflict: this.FlagAsConflict,
    });
    if (!resolved.Handled || !resolved.OperationInput) {
      this.ErrorMessage =
        resolved.ValidationError ?? 'Unable to decline referral assignment.';
      this.cdr.markForCheck();
      return;
    }

    const bannerLabel = this.FlagAsConflict
      ? 'Conflict of interest reported'
      : 'Referral assignment declined';
    await this.ExecuteServerResponse(
      'decline',
      resolved.OperationInput as object as RespondToReferralInput,
      bannerLabel,
      Boolean(resolved.MarkDone),
      Boolean(resolved.MarkRead),
    );
  }

  public OnOpenTarget(): void {
    if (!this.Notification) return;
    const resolved = this.driver.ResolveAction('open-target', this.Notification);
    if (resolved.NavigationIntent) {
      this.Navigate.emit(resolved.NavigationIntent);
    }
  }

  public OnToggleRead(): void {
    if (!this.Notification || this.Busy || this.IsSubmitting) return;
    this.MarkReadChange.emit({
      NotificationID: this.Notification.ID,
      Unread: !this.Notification.Unread,
    });
  }

  public OnMarkDone(): void {
    if (!this.Notification || this.IsDisabled) return;
    this.MarkDone.emit({ NotificationID: this.Notification.ID });
  }

  private formatUserError(err: Error | string): string {
    const raw = (err instanceof Error ? err.message : String(err)).trim();
    const lower = raw.toLowerCase();
    // Never surface SQL/database/network internals or raw UUIDs to end users.
    const unsafePatterns = [
      /\bselect\b|\binsert\b|\bupdate\b|\bdelete\b/i,
      /\bconstraint\b|\bforeign key\b|\bsql\b|\beconn/i,
      /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i,
    ];
    if (!raw || raw.length > 220 || unsafePatterns.some((re) => re.test(raw))) {
      return 'Unable to record your referral response right now. Please try again or open the assignment.';
    }
    const safeDomainMessages: Array<{ match: string; friendly?: string }> = [
      { match: 'conflict-check attestation' },
      { match: 'conflict of interest' },
      { match: 'sla deadline' },
      { match: 'already been resolved' },
      { match: 'not authorized' },
      { match: 'concurrent referral capacity' },
      { match: 'active standing' },
    ];
    if (safeDomainMessages.some((entry) => lower.includes(entry.match))) {
      return raw;
    }
    return 'Unable to record your referral response right now. Please try again or open the assignment.';
  }

  private async ExecuteServerResponse(
    actionKey: 'accept' | 'decline',
    input: RespondToReferralInput,
    successBannerLabel: string,
    markDone: boolean,
    markRead: boolean,
  ): Promise<void> {
    this.IsSubmitting = true;
    this.ErrorMessage = null;
    this.cdr.markForCheck();

    try {
      const outcome = await this.DispatchRespondToReferral(input);
      this.LocalResolvedBanner = {
        Label: successBannerLabel,
        Tone: actionKey === 'accept' ? 'success' : 'info',
        CompletedAt: new Date().toISOString(),
        Detail: `Status: ${outcome.AssignmentStatus}`,
      };
      this.ShowDeclineForm = false;
      this.DeclineReason = '';
      this.FlagAsConflict = false;
      if (markRead && this.Notification.Unread) {
        this.MarkReadChange.emit({
          NotificationID: this.Notification.ID,
          Unread: false,
        });
      }
      if (markDone) {
        this.MarkDone.emit({ NotificationID: this.Notification.ID });
      }
      this.ActionCompleted.emit({
        NotificationID: this.Notification.ID,
        ActionKey: actionKey,
        Outcome: outcome.AssignmentStatus,
      });
    } catch (err) {
      this.ErrorMessage = this.formatUserError(
        err instanceof Error ? err : String(err),
      );
    } finally {
      this.IsSubmitting = false;
      this.cdr.markForCheck();
    }
  }

  /**
   * Dispatches the response exclusively to the authoritative server-side
   * `Referrals.RespondToReferral` remote operation (never running non-atomic
   * entity mutations client-side in the browser).
   */
  private async DispatchRespondToReferral(
    input: RespondToReferralInput,
  ): Promise<ResponseOutcome> {
    if (this.ExecuteResponse) {
      return this.ExecuteResponse(input);
    }

    const op = new RespondToReferralOperationBase();
    const result = await op.Execute(input);
    if (result.Success && result.Output) {
      return result.Output;
    }
    throw new Error(result.ErrorMessage ?? 'Server rejected referral assignment response.');
  }
}

/**
 * Registers `ReferralAssignmentCardComponent` in `MJGlobal.Instance.ClassFactory`
 * under `'ReferralAssignmentCard'`.
 *
 * - Always registers against {@link ReferralsNotificationCardBase}.
 * - At runtime on Edge 10+, detects `BaseNotificationCardComponent` exported by
 *   `@memberjunction/ng-notifications` and registers directly against it so the
 *   Unified Inbox renders this custom card automatically.
 */
export function RegisterReferralAssignmentNotificationCard(): void {
  MJGlobal.Instance.ClassFactory.Register(
    ReferralsNotificationCardBase,
    ReferralAssignmentCardComponent,
    REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
    0,
    true,
  );

  const runtimeNgNotifications = MjNgNotifications as { BaseNotificationCardComponent?: object };
  const runtimeBase = runtimeNgNotifications.BaseNotificationCardComponent;
  if (typeof runtimeBase === 'function') {
    MJGlobal.Instance.ClassFactory.Register(
      runtimeBase,
      ReferralAssignmentCardComponent,
      REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
      0,
      true,
    );
  }
}
