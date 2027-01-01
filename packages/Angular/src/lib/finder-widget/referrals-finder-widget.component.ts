import { CommonModule } from '@angular/common';
import {
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  Component,
  Input,
  OnInit,
  inject,
} from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Metadata, RunView } from '@memberjunction/core';
import { MJButtonDirective } from '@memberjunction/ng-ui-components';
import {
  DomainVocabulary,
  MatchingEngine,
  SupportedDomain,
  VOCABULARY_PRESETS,
  VocabularyService,
} from '@mj-biz-apps/referrals-core';
import {
  ConflictCheckPartyEntity,
  JurisdictionEntity,
  PracticeAreaEntity,
  ProfessionalJurisdictionEntity,
  ProfessionalPracticeAreaEntity,
  ProfessionalProfileEntity,
  ReferralRequestEntity,
  ReferralsEngineBase,
} from '@mj-biz-apps/referrals-entities';

export interface FinderMatchItem {
  ProfileID: string;
  DisplayName: string;
  FirmName: string | null;
  Email: string;
  VerificationStatus: ProfessionalProfileEntity['VerificationStatus'];
  AvailabilityStatus: ProfessionalProfileEntity['AvailabilityStatus'];
  AverageResponseHours: number | null;
  AverageRating: number | null;
  ReadinessScore: number;
  Score: number;
  ExplainableMatchReasons?: string[];
  MatchSummary?: string;
  Bio?: string | null;
}

@Component({
  standalone: true,
  imports: [CommonModule, FormsModule, MJButtonDirective],
  selector: 'mj-referrals-finder',
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [`
    :host {
      display: block;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
      color: var(--mj-text-primary);
      box-sizing: border-box;
      max-width: 1080px;
      margin: 0 auto;
    }
    *, *:before, *:after { box-sizing: inherit; }
    .finder-container {
      background: var(--mj-bg-surface);
      border: 1px solid var(--mj-border-default);
      border-radius: 12px;
      overflow: hidden;
      box-shadow: 0 4px 6px -1px var(--mj-shadow-color), 0 2px 4px -2px var(--mj-shadow-color);
    }
    .finder-header {
      padding: 1.5rem 2rem;
      background: linear-gradient(135deg, var(--mj-finder-accent, var(--mj-brand-primary)), var(--mj-text-primary));
      color: var(--mj-bg-surface);
      display: flex;
      justify-content: space-between;
      align-items: center;
      flex-wrap: wrap;
      gap: 1rem;
    }
    .finder-title-group h2 {
      margin: 0 0 0.25rem 0;
      font-size: 1.4rem;
      font-weight: 700;
      color: var(--mj-bg-surface);
    }
    .finder-title-group p {
      margin: 0;
      font-size: 0.9rem;
      color: var(--mj-border-default);
    }
    .domain-badge {
      display: inline-flex;
      align-items: center;
      gap: 0.35rem;
      background: var(--mj-bg-surface-hover);
      border: 1px solid var(--mj-border-default);
      padding: 0.3rem 0.75rem;
      border-radius: 999px;
      font-size: 0.75rem;
      font-weight: 600;
      color: var(--mj-bg-surface);
    }
    .finder-body {
      padding: 1.5rem 2rem;
      display: flex;
      flex-direction: column;
      gap: 1.5rem;
    }
    .search-row {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
      gap: 1rem;
    }
    .form-group {
      display: flex;
      flex-direction: column;
      gap: 0.35rem;
    }
    .form-group label {
      font-size: 0.8rem;
      font-weight: 600;
      color: var(--mj-text-secondary);
    }
    .form-control {
      padding: 0.6rem 0.8rem;
      border: 1px solid var(--mj-border-default);
      border-radius: 6px;
      font-size: 0.88rem;
      color: var(--mj-text-primary);
      background: var(--mj-bg-surface);
      outline: none;
      transition: border-color 0.15s ease-in-out;
    }
    .form-control:focus {
      border-color: var(--mj-finder-accent, var(--mj-brand-primary));
      box-shadow: 0 0 0 3px var(--mj-bg-surface-hover);
    }
    .search-actions {
      display: flex;
      justify-content: flex-end;
      gap: 0.75rem;
      align-items: center;
      flex-wrap: wrap;
    }
    .span-2 { grid-column: span 2; }
    .probono-label { font-size: 0.8rem; color: var(--mj-text-muted); display: flex; align-items: center; gap: 0.35rem; }
    .finder-action-full-width { width: 100%; margin-top: 0.65rem; }
    .no-results { text-align: center; padding: 2rem; color: var(--mj-text-muted); }
    .card-badges { display: flex; gap: 0.35rem; margin: 0.3rem 0; }
    .readiness-badge {
      display: inline-flex;
      background: var(--mj-status-info-bg);
      color: var(--mj-status-info-text);
      border-radius: 999px;
      padding: 0.1rem 0.5rem;
      font-size: 0.72rem;
      font-weight: 600;
    }
    .modal-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 1rem; }
    .modal-title { margin: 0; font-size: 1.2rem; color: var(--mj-text-primary); }
    .icon-close-btn { font-size: 1.2rem; }
    .modal-form { display: flex; flex-direction: column; gap: 0.75rem; }
    .modal-actions { display: flex; justify-content: flex-end; gap: 0.75rem; margin-top: 0.75rem; }
    .intake-error {
      padding: 0.5rem;
      background: var(--mj-status-error-bg);
      border: 1px solid var(--mj-status-error-border);
      color: var(--mj-status-error-text);
      border-radius: 6px;
      font-size: 0.82rem;
    }
    .intake-success {
      padding: 0.75rem;
      background: var(--mj-status-success-bg);
      border: 1px solid var(--mj-status-success-border);
      color: var(--mj-status-success-text);
      border-radius: 6px;
      font-size: 0.88rem;
      font-weight: 600;
    }
    .results-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(320px, 1fr));
      gap: 1rem;
      margin-top: 0.5rem;
    }
    .pro-card {
      border: 1px solid var(--mj-border-default);
      border-radius: 8px;
      padding: 1rem 1.25rem;
      background: var(--mj-bg-surface);
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      gap: 0.75rem;
      transition: transform 0.15s ease, box-shadow 0.15s ease;
    }
    .pro-card:hover {
      transform: translateY(-2px);
      box-shadow: 0 4px 6px -1px var(--mj-shadow-color);
    }
    .card-top {
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      gap: 0.5rem;
    }
    .card-title {
      font-size: 1rem;
      font-weight: 700;
      color: var(--mj-text-primary);
      margin: 0;
    }
    .card-firm {
      font-size: 0.82rem;
      color: var(--mj-text-muted);
      margin-top: 0.15rem;
    }
    .score-badge {
      background: var(--mj-status-success-bg);
      color: var(--mj-status-success-text);
      border: 1px solid var(--mj-status-success-border);
      padding: 0.2rem 0.5rem;
      border-radius: 999px;
      font-size: 0.75rem;
      font-weight: 700;
    }
    .reasons-list {
      display: flex;
      flex-wrap: wrap;
      gap: 0.35rem;
      margin: 0.25rem 0;
    }
    .reason-chip {
      background: var(--mj-bg-page);
      border: 1px solid var(--mj-border-default);
      padding: 0.2rem 0.5rem;
      border-radius: 4px;
      font-size: 0.74rem;
      color: var(--mj-text-primary);
    }
    .card-stats {
      display: flex;
      gap: 1rem;
      font-size: 0.78rem;
      color: var(--mj-text-muted);
      border-top: 1px solid var(--mj-bg-surface-sunken);
      padding-top: 0.5rem;
    }
    .intake-modal-backdrop {
      position: fixed;
      top: 0; left: 0; right: 0; bottom: 0;
      background: var(--mj-bg-overlay);
      backdrop-filter: blur(4px);
      display: flex;
      align-items: center;
      justify-content: center;
      z-index: 10000;
      padding: 1rem;
    }
    .intake-modal {
      background: var(--mj-bg-surface);
      border-radius: 12px;
      max-width: 600px;
      width: 100%;
      max-height: 90vh;
      overflow-y: auto;
      padding: 1.5rem 2rem;
      box-shadow: 0 20px 25px -5px var(--mj-shadow-color), 0 10px 10px -5px var(--mj-shadow-color);
    }
    @media (max-width: 768px) {
      .finder-header { padding: 1rem; gap: 0.65rem; }
      .finder-title-group h2 { font-size: 1.2rem; }
      .finder-body { padding: 1rem; gap: 1rem; }
      .search-row { grid-template-columns: minmax(0, 1fr); gap: 0.75rem; }
      .span-2 { grid-column: span 1; }
      .form-control { width: 100%; max-width: 100%; min-width: 0; }
      .search-actions { justify-content: flex-start; gap: 0.5rem; }
      .results-grid { grid-template-columns: minmax(0, 1fr); gap: 0.85rem; }
      .pro-card { padding: 0.9rem; min-width: 0; }
      .card-top { flex-wrap: wrap; }
      .card-stats { flex-wrap: wrap; gap: 0.5rem 0.85rem; }
      .intake-modal { padding: 1rem; }
      .modal-actions { flex-wrap: wrap; }
    }
  `],
  template: `
    <div class="finder-container" [style.--mj-finder-accent]="AccentColor">
      <header class="finder-header">
        <div class="finder-title-group">
          <h2>Find a Verified {{ Vocab.ProfessionalLabel }}</h2>
          <p>Instant multi-criteria matching across {{ Vocab.PracticeAreaPluralLabel }} and {{ Vocab.JurisdictionPluralLabel }}</p>
        </div>
        <div class="domain-badge">
          <span>{{ Vocab.DomainKey }} Domain</span>
        </div>
      </header>

      <main class="finder-body">
        <div class="search-row">
          <div class="form-group">
            <label>{{ Vocab.PracticeAreaLabel }}</label>
            <select class="form-control" [(ngModel)]="SelectedPracticeAreaID">
              <option value="">All {{ Vocab.PracticeAreaPluralLabel }}</option>
              @for (pa of PracticeAreas; track pa.ID) {
                <option [value]="pa.ID">{{ pa.Name }}</option>
              }
            </select>
          </div>

          <div class="form-group">
            <label>{{ Vocab.JurisdictionLabel }}</label>
            <select class="form-control" [(ngModel)]="SelectedJurisdictionID">
              <option value="">All {{ Vocab.JurisdictionPluralLabel }}</option>
              @for (jur of Jurisdictions; track jur.ID) {
                <option [value]="jur.ID">{{ jur.Name }}</option>
              }
            </select>
          </div>

          <div class="form-group span-2">
            <label>{{ Vocab.MatterLabel }} Keywords or Summary</label>
            <input
              type="text"
              class="form-control"
              placeholder="e.g. Cross-border acquisition, regulatory compliance, Delaware governance"
              [(ngModel)]="MatterSummary"
              (keyup.enter)="ExecuteSearch()" />
          </div>
        </div>

        <div class="search-actions">
          <label class="probono-label">
            <input type="checkbox" [(ngModel)]="RequiresProBono" />
            Accepts Pro Bono / Financial Need
          </label>
          <button type="button" mjButton Variant="outline" (click)="ResetFilters()">Reset</button>
          <button type="button" mjButton Variant="primary" (click)="ExecuteSearch()" [disabled]="IsSearching">
            {{ IsSearching ? 'Searching...' : 'Find Matches' }}
          </button>
        </div>

        @if (Matches.length > 0) {
          <div class="results-grid">
            @for (pro of Matches; track pro.ProfileID) {
              <div class="pro-card">
                <div>
                  <div class="card-top">
                    <div>
                      <h4 class="card-title">{{ pro.DisplayName }}</h4>
                      <div class="card-firm">{{ pro.FirmName || 'Independent Practice' }}</div>
                    </div>
                    <span class="score-badge">{{ Math.round(pro.Score) }}% Match</span>
                  </div>
                  <div class="card-badges">
                    <span class="readiness-badge" [attr.aria-label]="'Readiness score ' + pro.ReadinessScore">
                      Readiness {{ pro.ReadinessScore }}
                    </span>
                  </div>

                  @if (pro.ExplainableMatchReasons?.length) {
                    <div class="reasons-list">
                      @for (reason of pro.ExplainableMatchReasons; track reason) {
                        <span class="reason-chip">{{ reason }}</span>
                      }
                    </div>
                  }
                </div>

                <div>
                  <div class="card-stats">
                    <span>SLA: {{ pro.AverageResponseHours != null ? (pro.AverageResponseHours + 'h') : 'N/A' }}</span>
                    <span>Rating: {{ pro.AverageRating != null ? (pro.AverageRating + '/5.0') : 'Unrated' }}</span>
                    <span>Status: {{ pro.AvailabilityStatus }}</span>
                  </div>
                  <button
                    type="button"
                    mjButton
                    Variant="primary"
                    class="finder-action-full-width"
                    (click)="SelectProfessional(pro)">
                    Request Referral
                  </button>
                </div>
              </div>
            }
          </div>
        } @else if (HasSearched && !IsSearching) {
          <div class="no-results">
            <p>No verified {{ Vocab.ProfessionalPluralLabel }} matched your current criteria.</p>
          </div>
        }
      </main>

      <!-- Referral Intake Modal -->
      @if (SelectedPro) {
        <div class="intake-modal-backdrop" (click)="CloseIntake()">
          <div class="intake-modal" (click)="$event.stopPropagation()">
            <div class="modal-header">
              <h3 class="modal-title">
                Request Referral with {{ SelectedPro.DisplayName }}
              </h3>
              <button type="button" mjButton Variant="icon" class="icon-close-btn" AriaLabel="Close referral request dialog" (click)="CloseIntake()">✕</button>
            </div>

            <div class="modal-form">
              <div class="form-group">
                <label>Your Name *</label>
                <input type="text" class="form-control" [(ngModel)]="IntakeSeekerName" placeholder="Full Name" />
              </div>

              <div class="form-group">
                <label>Your Email *</label>
                <input type="email" class="form-control" [(ngModel)]="IntakeSeekerEmail" placeholder="you@example.com" />
              </div>

              <div class="form-group">
                <label>Phone Number</label>
                <input type="tel" class="form-control" [(ngModel)]="IntakeSeekerPhone" placeholder="(555) 000-0000" />
              </div>

              <div class="form-group">
                <label>{{ Vocab.MatterLabel }} Title *</label>
                <input type="text" class="form-control" [(ngModel)]="IntakeMatterTitle" placeholder="Summary title of your inquiry" />
              </div>

              <div class="form-group">
                <label>{{ Vocab.MatterLabel }} Details</label>
                <textarea rows="3" class="form-control" [(ngModel)]="IntakeMatterSummary" placeholder="Please describe your legal or professional need..."></textarea>
              </div>

              @if (Vocab.ConflictCheckEnabled) {
                <div class="form-group">
                  <label>Adverse / Opposing Parties (for Conflict Check)</label>
                  <input type="text" class="form-control" [(ngModel)]="IntakeAdverseParty" placeholder="e.g. Counterparty or Company Name" />
                </div>
              }

              @if (IntakeErrorMessage) {
                <div class="intake-error">
                  {{ IntakeErrorMessage }}
                </div>
              }

              @if (IntakeSuccessMessage) {
                <div class="intake-success">
                  {{ IntakeSuccessMessage }}
                </div>
              } @else {
                <div class="modal-actions">
                  <button type="button" mjButton Variant="outline" (click)="CloseIntake()">Cancel</button>
                  <button type="button" mjButton Variant="primary" (click)="SubmitIntake()" [disabled]="IsSubmittingIntake">
                    {{ IsSubmittingIntake ? 'Submitting...' : 'Confirm Request' }}
                  </button>
                </div>
              }
            </div>
          </div>
        </div>
      }
    </div>
  `,
})
export class ReferralsFinderWidgetComponent implements OnInit {
  private readonly cdr = inject(ChangeDetectorRef);
  public readonly Math = Math;

  @Input('domain')
  public set Domain(val: string) {
    const normalized = val.trim().toLowerCase();
    const matchedKey = (Object.keys(VOCABULARY_PRESETS) as Array<keyof typeof VOCABULARY_PRESETS>).find(
      (k) =>
        k.toLowerCase() === normalized ||
        ((normalized === 'it' || normalized === 'itconsulting' || normalized === 'tech') && k === 'Consulting'),
    );
    if (matchedKey) {
      this.Vocab = { ...VOCABULARY_PRESETS[matchedKey] };
    }
  }

  @Input('accent-color')
  public AccentColor: string = 'var(--mj-brand-primary)';

  @Input('api-url')
  public ApiUrl: string = '';

  @Input('csp-nonce')
  public CspNonce: string = '';

  public Vocab: DomainVocabulary = { ...VOCABULARY_PRESETS.Legal };

  public PracticeAreas: PracticeAreaEntity[] = [];
  public Jurisdictions: JurisdictionEntity[] = [];

  public SelectedPracticeAreaID = '';
  public SelectedJurisdictionID = '';
  public MatterSummary = '';
  public RequiresProBono = false;

  public IsSearching = false;
  public HasSearched = false;
  public Matches: FinderMatchItem[] = [];

  public SelectedPro: FinderMatchItem | null = null;
  public IntakeSeekerName = '';
  public IntakeSeekerEmail = '';
  public IntakeSeekerPhone = '';
  public IntakeMatterTitle = '';
  public IntakeMatterSummary = '';
  public IntakeAdverseParty = '';
  public IsSubmittingIntake = false;
  public IntakeErrorMessage: string | null = null;
  public IntakeSuccessMessage: string | null = null;

  async ngOnInit(): Promise<void> {
    await this.LoadLookups();
    this.cdr.markForCheck();
  }

  public async LoadLookups(): Promise<void> {
    try {
      const md = new Metadata();
      await ReferralsEngineBase.Instance.Config(false, md.CurrentUser);
      this.PracticeAreas = [...ReferralsEngineBase.Instance.ActivePracticeAreas];
      this.Jurisdictions = [...ReferralsEngineBase.Instance.ActiveJurisdictions];
    } catch {
      // In standalone unauthenticated widget embed mode, gracefully handle lookups
    }
  }

  public async ExecuteSearch(): Promise<void> {
    this.IsSearching = true;
    this.HasSearched = true;
    this.cdr.markForCheck();

    try {
      const md = new Metadata();
      const rv =
        Metadata.Provider && typeof RunView.FromMetadataProvider === 'function'
          ? RunView.FromMetadataProvider(Metadata.Provider)
          : new RunView();
      const criteria = {
        PracticeAreaID: this.SelectedPracticeAreaID,
        JurisdictionID: this.SelectedJurisdictionID,
        RequiresProBono: this.RequiresProBono,
        MatterSummary: this.MatterSummary,
        MatterTitle: this.MatterSummary,
      };

      const [proRes, ppaRes, pjRes] = await rv.RunViews(
        [
          {
            EntityName: 'MJ_BizApps_Referrals: Professional Profiles',
            ExtraFilter: "IsActive = 1 AND VerificationStatus = 'Verified'",
            ResultType: 'simple',
          },
          {
            EntityName: 'MJ_BizApps_Referrals: Professional Practice Areas',
            ExtraFilter: this.SelectedPracticeAreaID ? `PracticeAreaID = '${this.SelectedPracticeAreaID}'` : '1=1',
            ResultType: 'simple',
          },
          {
            EntityName: 'MJ_BizApps_Referrals: Professional Jurisdictions',
            ExtraFilter: this.SelectedJurisdictionID ? `JurisdictionID = '${this.SelectedJurisdictionID}'` : '1=1',
            ResultType: 'simple',
          },
        ],
        md.CurrentUser,
      );

      if (proRes?.Success) {
        const rawPros = proRes.Results as ProfessionalProfileEntity[];
        const ppaRows = ppaRes?.Success ? (ppaRes.Results as ProfessionalPracticeAreaEntity[]) : [];
        const pjRows = pjRes?.Success ? (pjRes.Results as ProfessionalJurisdictionEntity[]) : [];
        const matchItems: FinderMatchItem[] = [];

        for (const p of rawPros) {
          const practiceLink = ppaRows.find(
            (pl) =>
              pl.ProfessionalProfileID === p.ID &&
              (!this.SelectedPracticeAreaID || pl.PracticeAreaID === this.SelectedPracticeAreaID),
          );

          const jurisdictionLink = pjRows.find(
            (jl) =>
              jl.ProfessionalProfileID === p.ID &&
              (!this.SelectedJurisdictionID || jl.JurisdictionID === this.SelectedJurisdictionID),
          );

          const scoreResult = MatchingEngine.ScoreCandidate({
            profile: p,
            practiceLink,
            jurisdictionLink,
            criteria: {
              ...criteria,
              PracticeAreaID: this.SelectedPracticeAreaID || 'pa-all',
              JurisdictionID: this.SelectedJurisdictionID || 'jur-all',
            },
            conflictParties: [],
            activeMatterParties: [],
          });

          // Disqualify ineligible candidates from match display (CR-02)
          if (!scoreResult.Eligible) {
            continue;
          }

          matchItems.push({
            ProfileID: p.ID,
            DisplayName: p.DisplayName,
            FirmName: p.FirmName,
            Email: p.Email,
            VerificationStatus: p.VerificationStatus,
            AvailabilityStatus: p.AvailabilityStatus,
            AverageResponseHours: p.AverageResponseHours,
            AverageRating: p.AverageRating,
            ReadinessScore: p.ReadinessScore ?? 0,
            Score: scoreResult.Score,
            ExplainableMatchReasons: scoreResult.ExplainableMatchReasons,
            MatchSummary: scoreResult.MatchSummary,
            Bio: p.Bio,
          });
        }

        this.Matches = matchItems.sort((a, b) => b.Score - a.Score);
      }
    } catch (err) {
      console.warn('Matching execution fallback:', err);
    } finally {
      this.IsSearching = false;
      this.cdr.markForCheck();
    }
  }

  public ResetFilters(): void {
    this.SelectedPracticeAreaID = '';
    this.SelectedJurisdictionID = '';
    this.MatterSummary = '';
    this.RequiresProBono = false;
    this.Matches = [];
    this.HasSearched = false;
    this.cdr.markForCheck();
  }

  public SelectProfessional(pro: FinderMatchItem): void {
    this.SelectedPro = pro;
    this.IntakeMatterTitle = this.MatterSummary || `Inquiry for ${pro.DisplayName}`;
    this.IntakeMatterSummary = this.MatterSummary;
    this.IntakeErrorMessage = null;
    this.IntakeSuccessMessage = null;
    this.cdr.markForCheck();
  }

  public CloseIntake(): void {
    this.SelectedPro = null;
    this.cdr.markForCheck();
  }

  public async SubmitIntake(): Promise<void> {
    if (!this.IntakeSeekerName.trim() || !this.IntakeSeekerEmail.trim() || !this.IntakeMatterTitle.trim()) {
      this.IntakeErrorMessage = 'Please fill in your name, email, and inquiry title.';
      this.cdr.markForCheck();
      return;
    }

    this.IsSubmittingIntake = true;
    this.IntakeErrorMessage = null;
    this.cdr.markForCheck();

    try {
      // Wire external HTTP ApiUrl transport fallback when running standalone without MJ provider (CR-03)
      if (this.ApiUrl && !Metadata.Provider) {
        const payload = {
          SeekerName: this.IntakeSeekerName.trim(),
          SeekerEmail: this.IntakeSeekerEmail.trim(),
          SeekerPhone: this.IntakeSeekerPhone.trim() || null,
          MatterTitle: this.IntakeMatterTitle.trim(),
          MatterSummary: this.IntakeMatterSummary.trim() || '',
          PracticeAreaID: this.SelectedPracticeAreaID || null,
          JurisdictionID: this.SelectedJurisdictionID || null,
          RequiresProBono: this.RequiresProBono,
          AdversePartyName: this.IntakeAdverseParty.trim() || null,
          PreferredProfessionalID: this.SelectedPro?.ProfileID || null,
        };
        const response = await fetch(`${this.ApiUrl.replace(/\/$/, '')}/api/referrals/intake`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload),
        });
        if (response.ok) {
          const resData = (await response.json()) as { RequestNumber?: string; ID?: string };
          this.IntakeSuccessMessage = `Referral request submitted successfully! Tracking reference: ${resData.RequestNumber || resData.ID || 'SUBMITTED'}. You will be contacted shortly.`;
          return;
        }
      }

      const md = new Metadata();
      await ReferralsEngineBase.Instance.Config(false, md.CurrentUser);
      const activeTiers = ReferralsEngineBase.Instance.ActiveReferralTiers;
      const tierId = activeTiers.length > 0 ? activeTiers[0].ID : '';

      const req = await md.GetEntityObject<ReferralRequestEntity>('MJ_BizApps_Referrals: Referral Requests');
      req.SeekerName = this.IntakeSeekerName.trim();
      req.SeekerEmail = this.IntakeSeekerEmail.trim();
      req.SeekerPhone = this.IntakeSeekerPhone.trim() || null;
      req.MatterTitle = this.IntakeMatterTitle.trim();
      req.MatterSummary = this.IntakeMatterSummary.trim() || '';
      req.RequiresProBono = this.RequiresProBono;
      req.UrgencyLevel = 'Standard';
      req.Status = 'Submitted';
      req.SubmittedAt = new Date();
      if (tierId) req.ReferralTierID = tierId;
      if (this.SelectedPracticeAreaID) req.PracticeAreaID = this.SelectedPracticeAreaID;
      if (this.SelectedJurisdictionID) req.JurisdictionID = this.SelectedJurisdictionID;
      if (this.SelectedPro?.ProfileID) req.AssignedProfessionalID = this.SelectedPro.ProfileID;

      const saved = await req.Save();
      if (saved) {
        // Persist conflict check adverse party if supplied (CR-04)
        if (this.IntakeAdverseParty.trim()) {
          try {
            const party = await md.GetEntityObject<ConflictCheckPartyEntity>(
              'MJ_BizApps_Referrals: Conflict Check Parties',
            );
            party.ReferralRequestID = req.ID;
            party.PartyName = this.IntakeAdverseParty.trim();
            party.PartyRole = 'Adverse';
            party.NormalizedName = this.IntakeAdverseParty.trim().toUpperCase();
            await party.Save();
          } catch (partyErr) {
            console.warn('Could not save adverse party record:', partyErr);
          }
        }

        this.IntakeSuccessMessage = `Referral request submitted successfully! Tracking reference: ${req.RequestNumber || req.ID}. You will be contacted shortly.`;
      } else {
        this.IntakeErrorMessage = 'Failed to submit referral request. Please try again.';
      }
    } catch (err) {
      this.IntakeErrorMessage = err instanceof Error ? err.message : 'An error occurred while submitting.';
    } finally {
      this.IsSubmittingIntake = false;
      this.cdr.markForCheck();
    }
  }
}
