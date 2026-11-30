import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, OnDestroy, OnInit, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { CompositeKey, Metadata, RunView } from '@memberjunction/core';
import { ResourceData } from '@memberjunction/core-entities';
import { RegisterClass } from '@memberjunction/global';
import { BaseResourceComponent, NavigationService } from '@memberjunction/ng-shared';
import {
  MJButtonDirective,
  MJPageBodyComponent,
  MJPageHeaderComponent,
  MJPageLayoutComponent,
} from '@memberjunction/ng-ui-components';
import {
  MJBadgeComponent,
  MJCardBodyDirective,
  MJCardComponent,
  MJCardHeaderDirective,
  MJIconComponent,
  MJRowComponent,
  MJRowContentDirective,
  MJRowLeadingDirective,
  MJRowTrailingDirective,
  MJSurfaceBodyDirective,
  MJSurfaceComponent,
} from '@memberjunction/ui-primitives-core/angular';
import {
  AssertValidUUID,
  AssignmentResponseAction,
  CapacityReadinessService,
  CascadeRoutingService,
  FeedbackOutcomeStatus,
  FeedbackSubmittedByType,
  OutcomeStatus,
  ReferralCredentialService,
  ReferralTelemetry,
  UUIDsEqual,
} from '@mj-biz-apps/referrals-core';
import {
  ConflictCheckPartyEntity,
  ProfessionalAvailabilityWindowEntity,
  ProfessionalProfileEntity,
  ReferralAssignmentEntity,
  ReferralFeedbackEntity,
  ReferralRequestEntity,
} from '@mj-biz-apps/referrals-entities';
import { ProInboxPreferences, ReferralsUiStateHelper } from '../services/referrals-ui-state.service.js';

/**
 * Tab 2: Member Pro Lead Inbox — Variant B Split Workbench.
 */
@RegisterClass(BaseResourceComponent, 'ReferralsProInboxResource')
@Component({
  standalone: true,
  selector: 'mj-referrals-pro-inbox',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [
    CommonModule,
    FormsModule,
    MJButtonDirective,
    MJPageLayoutComponent,
    MJPageHeaderComponent,
    MJPageBodyComponent,
    MJSurfaceComponent,
    MJSurfaceBodyDirective,
    MJCardComponent,
    MJCardHeaderDirective,
    MJCardBodyDirective,
    MJBadgeComponent,
    MJRowComponent,
    MJRowLeadingDirective,
    MJRowContentDirective,
    MJRowTrailingDirective,
    MJIconComponent,
  ],
  template: `
    <mj-page-layout>
      <mj-page-header Title="Member Pro Lead Inbox" Icon="fa-solid fa-inbox">
        <div class="toolbar" actions>
          @if (CurrentProfile) {
            <div class="capacity-controls">
              <mj-badge
                Tone="info"
                Variant="subtle"
                Size="xs"
                [Pill]="true"
                [AriaLabel]="'Readiness score ' + CurrentProfile.ReadinessScore"
              >
                Readiness: {{ CurrentProfile.ReadinessScore | number:'1.0-0' }}
              </mj-badge>
              <label class="cap-label">
                <span>Status</span>
                <select [(ngModel)]="ProfileAvailability" aria-label="Availability Status">
                  <option value="Available">Available</option>
                  <option value="Limited">Limited</option>
                  <option value="OnLeave">OnLeave</option>
                  <option value="Unavailable">Unavailable</option>
                </select>
              </label>
              <label class="cap-label">
                <span>Max Active ({{ CurrentProfile.ActiveReferralCount }}/{{ ProfileMaxConcurrent }})</span>
                <input
                  type="number"
                  min="1"
                  max="100"
                  [(ngModel)]="ProfileMaxConcurrent"
                  aria-label="Max Concurrent Referrals"
                />
              </label>
              <button type="button" mjButton Variant="outline" Size="sm" (click)="SaveProfileCapacity()" [disabled]="IsSavingCapacity">
                {{ IsSavingCapacity ? 'Saving...' : 'Update Capacity' }}
              </button>
              <button type="button" mjButton Variant="outline" Size="sm" (click)="ToggleAvailabilityManager()" [AriaLabel]="'Manage availability windows'">
                {{ ShowAvailabilityManager ? 'Hide Availability' : 'Manage Availability' }}
              </button>
            </div>
          }
          <select [(ngModel)]="Prefs.StatusFilter" (ngModelChange)="OnFilterChange()" aria-label="Status Filter">
            <option value="Offered">Pending SLA Offers</option>
            <option value="Accepted">Accepted Matters</option>
            <option value="All">All Assignments</option>
          </select>
          <button type="button" mjButton Variant="outline" Size="sm" (click)="Refresh()">Refresh</button>
        </div>
      </mj-page-header>
      <mj-page-body>
        <mj-surface class="inbox-surface" Level="bare" [Frameless]="true" Padding="none">
          <div mjSurfaceBody class="inbox-surface-body">
            @if (ShowAvailabilityManager) {
              <mj-card class="availability-manager" Level="base" Padding="md" Gap="sm" aria-label="Availability Manager">
                <h4 mjCardHeader class="availability-title">Manage Availability</h4>
                <div mjCardBody class="availability-body">
                  <div class="availability-grid">
                    <label class="cap-label">
                      <span>Mode</span>
                      <select [(ngModel)]="AvailabilityMode" aria-label="Availability Mode">
                        <option value="Paused">Pause (short break)</option>
                        <option value="OnLeave">Take Leave</option>
                        <option value="ReducedCapacity">Reduce Capacity</option>
                      </select>
                    </label>
                    <label class="cap-label">
                      <span>Starts</span>
                      <input type="date" [(ngModel)]="AvailabilityStartsAt" aria-label="Availability window start date" />
                    </label>
                    <label class="cap-label">
                      <span>Ends</span>
                      <input type="date" [(ngModel)]="AvailabilityEndsAt" aria-label="Availability window end date" />
                    </label>
                    @if (AvailabilityMode === 'ReducedCapacity') {
                      <label class="cap-label">
                        <span>Capacity Override</span>
                        <input type="number" min="0" [(ngModel)]="AvailabilityCapacityOverride" aria-label="Availability capacity override" />
                      </label>
                    }
                    <button type="button" mjButton Variant="primary" Size="sm" (click)="SaveAvailabilityWindow()" [disabled]="IsSavingAvailability">
                      {{ IsSavingAvailability ? 'Saving...' : 'Save Window' }}
                    </button>
                  </div>
                  @if (AvailabilityError) {
                    <mj-row Density="xs" Tone="error" class="action-banner">
                      <span mjRowLeading><mj-icon Name="alert-triangle" Size="xs" Tone="error" [Decorative]="true" /></span>
                      <span mjRowContent>{{ AvailabilityError }}</span>
                    </mj-row>
                  }
                </div>
              </mj-card>
            }

            <div class="split-workbench">
              <mj-card class="lead-list" Level="base" Padding="sm" Gap="xs">
                <div mjCardBody class="lead-list-body">
                  @for (a of Assignments; track a.ID) {
                    <mj-row
                      class="lead-item"
                      Density="md"
                      [Interactive]="true"
                      [Selected]="IsSelected(a)"
                      [attr.aria-label]="'Cascade offer number ' + a.CascadeOrder + ', status ' + a.Status"
                      (AfterSelect)="SelectAssignment(a)"
                    >
                      <div mjRowContent class="lead-row-content">
                        <div class="lead-top">
                          <strong>Cascade #{{ a.CascadeOrder }}</strong>
                          <mj-badge
                            [Tone]="GetAssignmentTone(a.Status)"
                            Variant="subtle"
                            Size="xs"
                            [Pill]="true"
                            [attr.data-status]="a.Status"
                          >
                            {{ a.Status }}
                          </mj-badge>
                        </div>
                        <div class="lead-meta">Score: {{ a.MatchScore | number:'1.0-1' }} • Conflict: {{ a.ConflictStatus }}</div>
                        @if (a.SLADeadlineAt) {
                          <div class="lead-sla" [class.sla-urgent]="IsSlaUrgent(a.SLADeadlineAt)">
                            SLA: {{ FormatSlaCountdown(a.SLADeadlineAt) }} ({{ a.SLADeadlineAt | date:'short' }})
                          </div>
                        }
                      </div>
                    </mj-row>
                  } @empty {
                    <div class="empty-state">No referral leads match the current filter.</div>
                  }
                </div>
              </mj-card>

              <mj-card class="lead-detail" Level="base" Padding="md" Gap="sm">
                <div mjCardBody class="lead-detail-body">
                  @if (SelectedAssignment; as active) {
                    <div class="detail-header">
                      <div>
                        <h3>{{ SelectedRequest?.MatterTitle || 'Referral Offer' }}</h3>
                        <div class="detail-sub">
                          Request {{ SelectedRequest?.RequestNumber }} • Seeker: {{ SelectedRequest?.SeekerName }}
                        </div>
                      </div>
                      @if (SelectedRequest) {
                        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenRequestRecord(SelectedRequest.ID)">
                          Open Request ↗
                        </button>
                      }
                    </div>

                    @if (ActionMessage) {
                      <mj-row Density="sm" Tone="info" class="action-banner">
                        <span mjRowLeading><mj-icon Name="info" Size="sm" Tone="info" [Decorative]="true" /></span>
                        <span mjRowContent>{{ ActionMessage }}</span>
                      </mj-row>
                    }

                    <div class="detail-summary">
                      <p>{{ SelectedRequest?.MatterSummary }}</p>
                    </div>

                    <div class="conflict-panel">
                      <div class="section-heading">
                        <mj-icon Name="alert-triangle" Size="sm" Tone="warning" [Decorative]="true" />
                        <h4>Conflict Screening Parties ({{ ConflictParties.length }})</h4>
                      </div>
                      @for (party of ConflictParties; track party.ID) {
                        <mj-row Density="sm" class="party-row">
                          <span mjRowContent>{{ party.PartyName }}</span>
                          <span mjRowTrailing>
                            <mj-badge Tone="neutral" Variant="outline" Size="xs" [Pill]="true">{{ party.PartyRole }}</mj-badge>
                          </span>
                        </mj-row>
                      } @empty {
                        <div class="empty-state">No adverse or related parties listed.</div>
                      }
                    </div>

                    @if (active.Status === 'Offered') {
                      <div class="response-box">
                        <textarea rows="2" [(ngModel)]="ResponseNotes" placeholder="Optional response notes or conflict detail..."></textarea>
                        <div class="response-actions">
                          <button type="button" mjButton Variant="success" Size="md" (click)="Respond('Accept')" [disabled]="IsActing">Accept Lead</button>
                          <button type="button" mjButton Variant="warning" Size="md" (click)="Respond('Decline')" [disabled]="IsActing">Decline</button>
                          <button type="button" mjButton Variant="danger" Size="md" (click)="Respond('ConflictReject')" [disabled]="IsActing">Flag Conflict</button>
                        </div>
                      </div>
                    }

                    @if (active.Status === 'Accepted') {
                      <div class="response-box" aria-label="Mark In Progress">
                        <div class="response-actions">
                          <button type="button" mjButton Variant="primary" Size="md" (click)="MarkInProgress()" [disabled]="IsActing">
                            {{ IsActing ? 'Updating...' : 'Mark In Progress' }}
                          </button>
                        </div>
                      </div>
                    }

                    @if (active.Status === 'Accepted' || active.Status === 'InProgress') {
                      <div class="feedback-panel" aria-label="Complete & Report Outcome">
                        <h4>Complete &amp; Report Outcome</h4>
                        <div class="feedback-grid">
                          <label class="cap-label">
                            <span>Outcome Status</span>
                            <select [(ngModel)]="CompletionOutcomeStatus" aria-label="Completion Outcome Status">
                              <option value="Engaged">Engaged</option>
                              <option value="Resolved">Resolved</option>
                              <option value="Withdrawn">Withdrawn</option>
                              <option value="NoEngagement">No Engagement</option>
                              <option value="Lost">Lost</option>
                            </select>
                          </label>
                          <label class="cap-label">
                            <span>Fee ($)</span>
                            <input type="number" min="0" step="0.01" [(ngModel)]="CompletionFeeAmount" aria-label="Fee Amount" />
                          </label>
                        </div>
                        <textarea
                          rows="2"
                          [(ngModel)]="CompletionNotes"
                          placeholder="Completion notes (resolution summary, next steps, etc.)..."
                        ></textarea>
                        <div class="response-actions">
                          <button type="button" mjButton Variant="primary" Size="md" [disabled]="IsCompleting" (click)="CompleteAndReportOutcome()">
                            {{ IsCompleting ? 'Completing...' : 'Complete & Report Outcome' }}
                          </button>
                        </div>
                      </div>
                    }

                    @if (active.Status === 'Accepted') {
                      <div class="feedback-panel" aria-label="Post-Acceptance Outcome & Feedback">
                        <h4>Post-Acceptance Outcome &amp; Feedback</h4>
                        <div class="feedback-grid">
                          <label class="cap-label">
                            <span>Rating (1–5 ★)</span>
                            <div class="star-row">
                              @for (star of [1, 2, 3, 4, 5]; track star) {
                                <button
                                  type="button"
                                  mjButton
                                  Variant="flat"
                                  Size="sm"
                                  class="star-btn"
                                  [class.star-active]="star <= FeedbackRating"
                                  [AriaLabel]="'Rate ' + star + ' of 5 stars'"
                                  (click)="FeedbackRating = star"
                                >
                                  ★
                                </button>
                              }
                            </div>
                          </label>
                          <label class="cap-label">
                            <span>Outcome Status</span>
                            <select [(ngModel)]="FeedbackOutcome">
                              <option value="Engaged">Engaged</option>
                              <option value="ConsultedOnly">Consulted Only</option>
                              <option value="NoResponse">No Response</option>
                              <option value="NotAFit">Not A Fit</option>
                              <option value="Resolved">Resolved</option>
                            </select>
                          </label>
                          <label class="cap-label">
                            <span>Submitted By</span>
                            <select [(ngModel)]="FeedbackSubmittedBy">
                              <option value="Professional">Professional</option>
                              <option value="Seeker">Seeker</option>
                              <option value="Operator">Operator</option>
                            </select>
                          </label>
                        </div>
                        <textarea
                          rows="2"
                          [(ngModel)]="FeedbackComments"
                          placeholder="Capture engagement outcome, resolution notes, or client feedback..."
                        ></textarea>
                        <div class="response-actions">
                          <button
                            type="button"
                            mjButton
                            Variant="success"
                            Size="md"
                            [disabled]="IsSubmittingFeedback"
                            (click)="SubmitFeedbackOutcome()"
                          >
                            {{ IsSubmittingFeedback ? 'Saving Feedback...' : 'Submit Outcome & Feedback' }}
                          </button>
                        </div>
                      </div>
                    }
                  } @else {
                    <div class="empty-detail">Select an assignment from the left workbench to inspect conflict parties and respond within SLA.</div>
                  }
                </div>
              </mj-card>
            </div>
          </div>
        </mj-surface>
      </mj-page-body>
    </mj-page-layout>
  `,
  styles: [`
    .inbox-surface { width: 100%; height: 100%; }
    .inbox-surface-body { display: flex; flex-direction: column; height: 100%; }
    .toolbar { display: flex; gap: var(--mj-space-2, 0.5rem); align-items: center; }
    .toolbar select {
      background: var(--mj-bg-surface);
      color: var(--mj-text-primary);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      padding: var(--mj-space-1-5, 0.4rem) var(--mj-space-2-5, 0.65rem);
    }
    .availability-manager { margin: var(--mj-space-4, 1rem) var(--mj-space-4, 1rem) 0 var(--mj-space-4, 1rem); }
    .availability-title { margin: 0; font-size: 0.92rem; color: var(--mj-text-primary); }
    .availability-body { display: flex; flex-direction: column; gap: var(--mj-space-2, 0.5rem); }
    .availability-grid { display: flex; flex-wrap: wrap; gap: var(--mj-space-3, 0.75rem); align-items: center; }
    .availability-grid input[type="date"] {
      background: var(--mj-bg-surface);
      color: var(--mj-text-primary);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      padding: var(--mj-space-1, 0.28rem) var(--mj-space-2, 0.45rem);
      font-size: 0.8rem;
    }
    .split-workbench {
      display: grid;
      grid-template-columns: minmax(280px, 360px) minmax(0, 1fr);
      gap: var(--mj-space-4, 1rem);
      padding: var(--mj-space-4, 1rem);
      height: 100%;
    }
    .lead-list, .lead-detail { overflow-y: auto; }
    .lead-list-body { display: flex; flex-direction: column; gap: var(--mj-space-2, 0.55rem); }
    .lead-item {
      width: 100%;
      border-color: var(--mj-border-default);
      background: var(--mj-bg-surface);
    }
    .lead-row-content { display: flex; flex-direction: column; gap: var(--mj-space-1, 0.2rem); width: 100%; }
    .lead-top { display: flex; justify-content: space-between; align-items: center; gap: var(--mj-space-2, 0.5rem); width: 100%; }
    .lead-meta, .lead-sla { font-size: 0.78rem; color: var(--mj-text-secondary); margin-top: var(--mj-space-0-5, 0.15rem); }
    .lead-sla.sla-urgent { color: var(--mj-status-error-text); font-weight: 600; }
    .capacity-controls { display: flex; align-items: center; gap: var(--mj-space-2, 0.5rem); margin-right: var(--mj-space-2, 0.5rem); }
    .cap-label { display: flex; align-items: center; gap: var(--mj-space-1, 0.3rem); font-size: 0.78rem; color: var(--mj-text-secondary); }
    .cap-label select, .cap-label input {
      background: var(--mj-bg-surface);
      color: var(--mj-text-primary);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      padding: var(--mj-space-1, 0.28rem) var(--mj-space-2, 0.45rem);
      font-size: 0.8rem;
    }
    .cap-label input { width: 4rem; }
    .lead-detail-body { display: flex; flex-direction: column; gap: var(--mj-space-3, 0.75rem); }
    .detail-header { display: flex; justify-content: space-between; align-items: flex-start; gap: var(--mj-space-4, 1rem); }
    .detail-header h3 { margin: 0 0 var(--mj-space-1, 0.25rem) 0; color: var(--mj-text-primary); }
    .detail-sub { font-size: 0.82rem; color: var(--mj-text-secondary); }
    .detail-summary { font-size: 0.9rem; color: var(--mj-text-primary); }
    .detail-summary p { margin: 0; }
    .conflict-panel {
      border-top: 1px solid var(--mj-border-default);
      padding-top: var(--mj-space-3, 0.75rem);
      display: flex;
      flex-direction: column;
      gap: var(--mj-space-1, 0.25rem);
    }
    .section-heading { display: flex; align-items: center; gap: var(--mj-space-2, 0.5rem); margin-bottom: var(--mj-space-1, 0.25rem); }
    .section-heading h4 { margin: 0; font-size: 0.95rem; color: var(--mj-text-primary); }
    .party-row {
      --mj-row-padding-inline: 0;
      --mj-row-padding-block: var(--mj-space-1-5, 0.35rem);
      --mj-row-min-height: auto;
      border-bottom: 1px solid var(--mj-border-subtle, var(--mj-border-default));
      font-size: 0.86rem;
    }
    .response-box textarea {
      width: 100%;
      background: var(--mj-bg-surface);
      color: var(--mj-text-primary);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      padding: var(--mj-space-2, 0.5rem);
      margin-bottom: var(--mj-space-2-5, 0.65rem);
    }
    .response-actions { display: flex; gap: var(--mj-space-2, 0.5rem); }
    .feedback-panel {
      border-top: 1px solid var(--mj-border-default);
      padding-top: var(--mj-space-3-5, 0.9rem);
      margin-top: var(--mj-space-2, 0.5rem);
      display: flex;
      flex-direction: column;
      gap: var(--mj-space-2-5, 0.7rem);
    }
    .feedback-panel h4 {
      margin: 0;
      font-size: 0.95rem;
      color: var(--mj-text-primary);
    }
    .feedback-grid {
      display: flex;
      flex-wrap: wrap;
      gap: var(--mj-space-4, 1rem);
      align-items: center;
    }
    .feedback-panel textarea {
      width: 100%;
      background: var(--mj-bg-surface);
      color: var(--mj-text-primary);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      padding: var(--mj-space-2, 0.5rem);
    }
    .star-row { display: flex; gap: var(--mj-space-1, 0.25rem); }
    .star-btn {
      background: var(--mj-bg-surface);
      color: var(--mj-text-muted);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 4px);
      padding: var(--mj-space-0-5, 0.2rem) var(--mj-space-1-5, 0.45rem);
      cursor: pointer;
      font-size: 0.95rem;
    }
    .star-btn.star-active {
      background: var(--mj-status-warning-bg);
      color: var(--mj-status-warning-text);
      border-color: var(--mj-status-warning-border);
    }
    .action-banner { font-size: 0.85rem; }
    .empty-state, .empty-detail { color: var(--mj-text-secondary); font-size: 0.86rem; padding: var(--mj-space-4, 1rem) 0; }
  `],
})
export class ReferralsProInboxComponent extends BaseResourceComponent implements OnInit, OnDestroy {
  private readonly cdr = inject(ChangeDetectorRef);
  protected readonly navService = inject(NavigationService);
  private slaTimerId: ReturnType<typeof setInterval> | null = null;

  public Assignments: ReferralAssignmentEntity[] = [];
  public SelectedAssignment: ReferralAssignmentEntity | null = null;
  public SelectedRequest: ReferralRequestEntity | null = null;
  public ConflictParties: ConflictCheckPartyEntity[] = [];
  public CurrentProfile: ProfessionalProfileEntity | null = null;
  public ProfileAvailability: ProfessionalProfileEntity['AvailabilityStatus'] = 'Available';
  public ProfileMaxConcurrent = 5;
  public IsSavingCapacity = false;
  public Prefs: ProInboxPreferences = { StatusFilter: 'Offered' };
  public ResponseNotes = '';
  public FeedbackRating = 5;
  public FeedbackOutcome: FeedbackOutcomeStatus = 'Engaged';
  public FeedbackSubmittedBy: FeedbackSubmittedByType = 'Professional';
  public FeedbackComments = '';
  public IsSubmittingFeedback = false;
  public ActionMessage = '';
  public IsActing = false;
  public NowMs = Date.now();
  public ShowAvailabilityManager = false;
  public AvailabilityMode: ProfessionalAvailabilityWindowEntity['WindowType'] = 'Paused';
  public AvailabilityStartsAt = '';
  public AvailabilityEndsAt = '';
  public AvailabilityCapacityOverride: number | null = null;
  public IsSavingAvailability = false;
  public AvailabilityError = '';
  public CompletionOutcomeStatus: OutcomeStatus = 'Resolved';
  public CompletionFeeAmount: number | null = null;
  public CompletionNotes = '';
  public IsCompleting = false;

  async ngOnInit(): Promise<void> {
    super.ngOnInit();
    this.Prefs = ReferralsUiStateHelper.LoadProInboxPreferences();
    this.slaTimerId = setInterval(() => {
      this.NowMs = Date.now();
      this.cdr.markForCheck();
    }, 30_000);
    await this.Refresh();
    ReferralTelemetry.RecordOperation({
      Operation: 'ProInboxView',
      Route: 'app/Referrals/pro-inbox',
      ElapsedMs: 1,
    });
    this.NotifyLoadComplete();
    this.cdr.markForCheck();
  }

  ngOnDestroy(): void {
    if (this.slaTimerId) {
      clearInterval(this.slaTimerId);
      this.slaTimerId = null;
    }
  }

  public IsSelected(assignment: ReferralAssignmentEntity): boolean {
    return UUIDsEqual(this.SelectedAssignment?.ID, assignment.ID);
  }

  public GetAssignmentTone(status: ReferralAssignmentEntity['Status'] | string): 'success' | 'error' | 'warning' | 'info' {
    if (status === 'Accepted' || status === 'InProgress' || status === 'Completed') return 'success';
    if (status === 'ConflictRejected' || status === 'Expired') return 'error';
    if (status === 'Declined') return 'warning';
    return 'info';
  }

  public FormatSlaCountdown(deadline: Date | string | null | undefined): string {
    if (!deadline) return 'No SLA';
    const diffMs = new Date(deadline).getTime() - this.NowMs;
    if (diffMs <= 0) return 'Expired';
    const totalMinutes = Math.floor(diffMs / 60_000);
    const hours = Math.floor(totalMinutes / 60);
    const minutes = totalMinutes % 60;
    return hours > 0 ? `${hours}h ${minutes}m left` : `${minutes}m left`;
  }

  public IsSlaUrgent(deadline: Date | string | null | undefined): boolean {
    if (!deadline) return false;
    const diffMs = new Date(deadline).getTime() - this.NowMs;
    return diffMs <= 2 * 60 * 60 * 1000;
  }

  public async OnFilterChange(): Promise<void> {
    await ReferralsUiStateHelper.SaveProInboxPreferences(this.Prefs);
    await this.Refresh();
  }

  public async Refresh(): Promise<void> {
    const rv = new RunView();
    const md = new Metadata();
    const currentUser = md.CurrentUser;
    const userId = currentUser?.ID;

    if (userId) {
      const safeUserId = AssertValidUUID(userId, 'CurrentUser.ID');
      const profileRes = await rv.RunView<ProfessionalProfileEntity>(
        {
          EntityName: 'MJ_BizApps_Referrals: Professional Profiles',
          ExtraFilter: `UserID = '${safeUserId}' AND IsActive = 1`,
          MaxRows: 1,
          ResultType: 'entity_object',
        },
        currentUser,
      );
      this.CurrentProfile =
        profileRes.Success && profileRes.Results.length > 0 ? profileRes.Results[0] : null;
      if (this.CurrentProfile) {
        this.ProfileAvailability = this.CurrentProfile.AvailabilityStatus;
        this.ProfileMaxConcurrent = this.CurrentProfile.MaxConcurrentReferrals;
      }
    }

    const filters: string[] = [];
    if (this.CurrentProfile) {
      const safeProfileId = AssertValidUUID(this.CurrentProfile.ID, 'ProfessionalProfileID');
      filters.push(`ProfessionalProfileID = '${safeProfileId}'`);
    } else {
      // Fail-closed for non-linked users: do not expose another professional's assignments
      this.Assignments = [];
      this.SelectedAssignment = null;
      this.cdr.markForCheck();
      return;
    }

    if (this.Prefs.StatusFilter !== 'All') {
      filters.push(`Status = '${this.Prefs.StatusFilter}'`);
    }

    const res = await rv.RunView<ReferralAssignmentEntity>(
      {
        EntityName: 'MJ_BizApps_Referrals: Referral Assignments',
        ExtraFilter: filters.join(' AND '),
        OrderBy: 'SLADeadlineAt ASC',
        ResultType: 'entity_object',
      },
      currentUser,
    );
    this.Assignments = res.Success ? res.Results : [];
    if (this.Assignments.length > 0 && !this.SelectedAssignment) {
      await this.SelectAssignment(this.Assignments[0]);
    }
    this.cdr.markForCheck();
  }

  public async SaveProfileCapacity(): Promise<void> {
    if (!this.CurrentProfile) return;
    this.IsSavingCapacity = true;
    this.cdr.markForCheck();
    try {
      this.CurrentProfile.AvailabilityStatus = this.ProfileAvailability;
      this.CurrentProfile.MaxConcurrentReferrals = Math.max(1, Math.min(100, Number(this.ProfileMaxConcurrent) || 1));
      const saved = await this.CurrentProfile.Save();
      this.ActionMessage = saved
        ? `Updated availability to ${this.CurrentProfile.AvailabilityStatus} (max ${this.CurrentProfile.MaxConcurrentReferrals}).`
        : this.CurrentProfile.LatestResult?.CompleteMessage ?? 'Failed to update profile capacity.';
    } finally {
      this.IsSavingCapacity = false;
      this.cdr.markForCheck();
    }
  }

  public ToggleAvailabilityManager(): void {
    this.ShowAvailabilityManager = !this.ShowAvailabilityManager;
    this.AvailabilityError = '';
    this.cdr.markForCheck();
  }

  public async SaveAvailabilityWindow(): Promise<void> {
    if (!this.CurrentProfile) return;
    this.AvailabilityError = '';
    if (!this.AvailabilityStartsAt || !this.AvailabilityEndsAt) {
      this.AvailabilityError = 'Both a start and end date are required.';
      this.cdr.markForCheck();
      return;
    }
    const startsAt = new Date(this.AvailabilityStartsAt);
    const endsAt = new Date(this.AvailabilityEndsAt);
    if (endsAt.getTime() <= startsAt.getTime()) {
      this.AvailabilityError = 'End date must be after the start date.';
      this.cdr.markForCheck();
      return;
    }
    if (this.AvailabilityMode === 'ReducedCapacity' && (this.AvailabilityCapacityOverride == null || this.AvailabilityCapacityOverride < 0)) {
      this.AvailabilityError = 'A non-negative Capacity Override is required for Reduced Capacity windows.';
      this.cdr.markForCheck();
      return;
    }
    this.IsSavingAvailability = true;
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      await CapacityReadinessService.SetAvailabilityWindow(
        {
          ProfessionalProfileID: this.CurrentProfile.ID,
          WindowType: this.AvailabilityMode,
          StartsAt: startsAt,
          EndsAt: endsAt,
          CapacityOverride: this.AvailabilityMode === 'ReducedCapacity' ? this.AvailabilityCapacityOverride : null,
          Reason: `${this.AvailabilityMode} window set from Pro Inbox.`,
        },
        md.CurrentUser,
      );
      this.ActionMessage = `Saved ${this.AvailabilityMode} window from ${this.AvailabilityStartsAt} to ${this.AvailabilityEndsAt}.`;
      this.ShowAvailabilityManager = false;
      this.AvailabilityStartsAt = '';
      this.AvailabilityEndsAt = '';
      this.AvailabilityCapacityOverride = null;
    } catch (err) {
      this.AvailabilityError = err instanceof Error ? err.message : 'Failed to save availability window.';
    } finally {
      this.IsSavingAvailability = false;
      this.cdr.markForCheck();
    }
  }

  public async MarkInProgress(): Promise<void> {
    if (!this.SelectedAssignment) return;
    this.IsActing = true;
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      const result = await CascadeRoutingService.MarkInProgress(this.SelectedAssignment.ID, md.CurrentUser);
      this.ActionMessage = `Assignment is now ${result.AssignmentStatus}; request is now ${result.RequestStatus}.`;
      await this.Refresh();
    } finally {
      this.IsActing = false;
      this.cdr.markForCheck();
    }
  }

  public async CompleteAndReportOutcome(): Promise<void> {
    if (!this.SelectedAssignment) return;
    this.IsCompleting = true;
    this.ActionMessage = '';
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      const result = await CascadeRoutingService.CompleteReferral(
        {
          ReferralAssignmentID: this.SelectedAssignment.ID,
          OutcomeStatus: this.CompletionOutcomeStatus,
          CompletionNotes: this.CompletionNotes.trim() || undefined,
          FeeAmount: this.CompletionFeeAmount,
        },
        md.CurrentUser,
      );
      this.ActionMessage = `Referral completed as ${this.CompletionOutcomeStatus}. Request is now ${result.RequestStatus}.`;
      this.CompletionNotes = '';
      this.CompletionFeeAmount = null;
      await this.Refresh();
    } catch (err) {
      this.ActionMessage = err instanceof Error ? err.message : 'Failed to complete referral.';
    } finally {
      this.IsCompleting = false;
      this.cdr.markForCheck();
    }
  }

  public async SelectAssignment(assignment: ReferralAssignmentEntity): Promise<void> {
    this.SelectedAssignment = assignment;
    this.ActionMessage = '';
    const safeRequestId = AssertValidUUID(assignment.ReferralRequestID, 'ReferralRequestID');
    const rv = new RunView();
    const md = new Metadata();
    const results = await rv.RunViews(
      [
        {
          EntityName: 'MJ_BizApps_Referrals: Referral Requests',
          ExtraFilter: `ID = '${safeRequestId}'`,
          ResultType: 'entity_object',
        },
        {
          EntityName: 'MJ_BizApps_Referrals: Conflict Check Parties',
          ExtraFilter: `ReferralRequestID = '${safeRequestId}'`,
          ResultType: 'entity_object',
        },
      ],
      md.CurrentUser,
    );
    this.SelectedRequest =
      results[0]?.Success && results[0].Results.length > 0
        ? (results[0].Results[0] as ReferralRequestEntity)
        : null;
    this.ConflictParties = results[1]?.Success
      ? (results[1].Results as ConflictCheckPartyEntity[])
      : [];
    this.cdr.markForCheck();
  }

  public async Respond(action: AssignmentResponseAction): Promise<void> {
    if (!this.SelectedAssignment) return;
    this.IsActing = true;
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      const outcome = await CascadeRoutingService.RespondToAssignment(
        {
          ReferralAssignmentID: this.SelectedAssignment.ID,
          Action: action,
          Notes: this.ResponseNotes || undefined,
          DeclineReason: action !== 'Accept' ? this.ResponseNotes || action : undefined,
        },
        md.CurrentUser,
      );
      this.ActionMessage = `Recorded ${outcome.AssignmentStatus}. Request status is now ${outcome.RequestStatus}.`;
      this.ResponseNotes = '';
      await this.Refresh();
    } finally {
      this.IsActing = false;
      this.cdr.markForCheck();
    }
  }

  public async SubmitFeedbackOutcome(): Promise<void> {
    if (!this.SelectedAssignment) return;
    this.IsSubmittingFeedback = true;
    this.ActionMessage = '';
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      const result = await ReferralCredentialService.Instance.SubmitReferralFeedback(
        {
          ReferralAssignmentID: this.SelectedAssignment.ID,
          ReferralRequestID: this.SelectedAssignment.ReferralRequestID,
          ProfessionalProfileID: this.SelectedAssignment.ProfessionalProfileID,
          SubmittedByType: this.FeedbackSubmittedBy,
          Rating: Math.max(1, Math.min(5, Number(this.FeedbackRating) || 5)),
          OutcomeStatus: this.FeedbackOutcome,
          Comments: this.FeedbackComments.trim() || null,
        },
        md.CurrentUser,
      );

      this.FeedbackComments = '';
      this.ActionMessage = `Saved ${this.FeedbackOutcome} outcome (${this.FeedbackRating} ★). Profile rating is now ${result.AverageRating ?? 'N/A'} across ${result.TotalCompletedCount} completed referral(s).`;
      await this.Refresh();
    } catch (err) {
      this.ActionMessage = err instanceof Error ? err.message : 'Failed to submit referral feedback.';
    } finally {
      this.IsSubmittingFeedback = false;
      this.cdr.markForCheck();
    }
  }

  public OpenRequestRecord(id: string): void {
    this.navService.OpenEntityRecord('MJ_BizApps_Referrals: Referral Requests', CompositeKey.FromID(id));
  }

  async GetResourceDisplayName(_data: ResourceData): Promise<string> {
    return 'Pro Lead Inbox';
  }

  async GetResourceIconClass(_data: ResourceData): Promise<string> {
    return 'fa-solid fa-inbox';
  }
}
