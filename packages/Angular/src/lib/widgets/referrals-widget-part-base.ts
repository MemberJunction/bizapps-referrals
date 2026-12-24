import { ChangeDetectorRef, Directive, EventEmitter, inject, Input, Output, type DoCheck, type ProviderToken } from '@angular/core';
import { CompositeKey, type IMetadataProvider } from '@memberjunction/core';
import {
  IsJsonObject,
  type ComponentEvent,
  type ComponentProperty,
  type JsonObject,
  type JsonValue,
  type WidgetHostProps,
  type WidgetNotificationSeverity,
  type WidgetSettingsSchema,
  type WidgetSizeClass,
  type WidgetSurface,
} from '@memberjunction/interactive-component-types';
import {
  BaseDashboardPart,
  BuildWidgetDiscoveryFromCompiledClass,
  type CompiledWidgetComponentInstance,
  type DashboardPanel,
  type WidgetDiscoveryMetadata,
} from '@memberjunction/ng-dashboard-viewer';
import { NavigationService, SharedService } from '@memberjunction/ng-shared';
import { REFERRALS_ENTITIES } from './referrals-widget-data.js';
import { IsRunViewCapableProvider, ReferralsWidgetReader } from './referrals-widget-reader.js';

export const REFERRALS_APP_NAME = 'Referrals';
export const REFERRALS_APP_ICON = 'fa-solid fa-scale-balanced';
export const REFERRALS_WIDGET_NAMESPACE = 'Referrals/Widgets';
export const REFERRALS_WIDGET_CATEGORY = 'Referrals';

export const COMPACT_WIDGET_SURFACES: readonly WidgetSurface[] = [
  'home',
  'dashboard',
  'tray',
  'desktop-widget',
  'companion',
];
export const WIDE_WIDGET_SURFACES: readonly WidgetSurface[] = ['home', 'dashboard'];

export interface ReferralsWidgetDescriptorOptions {
  readonly Name: string;
  readonly Title: string;
  readonly Description: string;
  readonly Icon: string;
  readonly Wide?: boolean;
  readonly DefaultRowSpan?: number;
  readonly SupportedSurfaces?: readonly WidgetSurface[];
  readonly Properties?: readonly ComponentProperty[];
  readonly Events?: readonly ComponentEvent[];
  readonly SettingsSchema?: WidgetSettingsSchema;
}

/**
 * Shared discovery metadata builder for compiled BizApps Referrals widgets.
 */
export function DescribeReferralsWidget(
  compiledWidgetClassName: string,
  options: ReferralsWidgetDescriptorOptions,
): WidgetDiscoveryMetadata {
  const wide = options.Wide ?? false;
  return BuildWidgetDiscoveryFromCompiledClass(compiledWidgetClassName, {
    Name: options.Name,
    Title: options.Title,
    Description: options.Description,
    Icon: options.Icon,
    Category: REFERRALS_WIDGET_CATEGORY,
    ApplicationName: REFERRALS_APP_NAME,
    ApplicationIcon: REFERRALS_APP_ICON,
    SelfHeaded: true,
    DefaultSizeClass: wide ? 'wide' : 'md',
    DefaultColSpan: wide ? 12 : 6,
    DefaultRowSpan: options.DefaultRowSpan ?? (wide ? 4 : 3),
    SupportedSurfaces: options.SupportedSurfaces ?? (wide ? WIDE_WIDGET_SURFACES : COMPACT_WIDGET_SURFACES),
    Properties: options.Properties ?? [],
    Events: options.Events ?? [],
    SettingsSchema: options.SettingsSchema,
  });
}

export function TryInjectOptional<T>(token: ProviderToken<T>): T | null {
  try {
    return inject(token, { optional: true });
  } catch {
    return null;
  }
}

export function NormalizeReferralsWidgetSizeClass(
  value: string | null | undefined,
  fallback: WidgetSizeClass,
): WidgetSizeClass {
  switch (value) {
    case 'compact':
    case 'sm':
    case 'md':
    case 'lg':
    case 'wide':
    case 'tall':
      return value;
    default:
      return fallback;
  }
}

export const REFERRALS_WIDGET_START = `
  <section class="ref-widget" [attr.data-surface]="SurfaceKind" [attr.data-size]="SizeClass">
    <header class="ref-widget-header">
      <div class="ref-widget-title-group">
        <i [class]="HeaderIcon + ' ref-widget-icon'" aria-hidden="true"></i>
        <h3 class="ref-widget-title">{{ WidgetTitle }}</h3>
      </div>
      <div class="ref-widget-header-actions">
        <ng-content select="[widget-actions]"></ng-content>
        @if (!ErrorMessage) {
          <button
            type="button"
            mjButton
            Variant="flat"
            Size="sm"
            [AriaLabel]="'Refresh ' + WidgetTitle"
            [disabled]="IsLoading"
            (click)="Reload()"
          >
            <i class="fa-solid fa-rotate-right" aria-hidden="true"></i>
          </button>
        }
      </div>
    </header>
    <div class="ref-widget-body">
      @if (IsLoading) {
        <div class="ref-widget-state" role="status">
          <i class="fa-solid fa-spinner fa-spin" aria-hidden="true"></i>
          <span>Loading...</span>
        </div>
      } @else if (ErrorMessage) {
        <div class="ref-widget-error" role="alert">
          <span>{{ ErrorMessage }}</span>
          <button type="button" mjButton Variant="outline" Size="sm" (click)="Reload()">Retry</button>
        </div>
      } @else if (Data; as data) {
`;

export const REFERRALS_WIDGET_END = `
      } @else {
        <p class="ref-widget-empty" role="status">{{ EmptyText }}</p>
      }
    </div>
  </section>
`;

export const REFERRALS_WIDGET_STYLES = `
  :host {
    display: block;
    box-sizing: border-box;
    height: 100%;
    min-width: 0;
    color: var(--mj-text-primary);
    font-family: var(--mj-font-family, inherit);
  }
  *, *::before, *::after {
    box-sizing: border-box;
  }
  .ref-widget {
    display: flex;
    flex-direction: column;
    height: 100%;
    min-height: 0;
    background: var(--mj-bg-surface);
    border: 1px solid var(--mj-border-default);
    border-radius: var(--mj-radius-md, 8px);
    overflow: hidden;
  }
  .ref-widget-header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--mj-space-2, 0.5rem);
    padding: var(--mj-space-3, 0.75rem) var(--mj-space-3-5, 0.875rem);
    border-bottom: 1px solid var(--mj-border-subtle, var(--mj-border-default));
    background: var(--mj-bg-surface-card, var(--mj-bg-surface));
    flex-shrink: 0;
  }
  .ref-widget-title-group {
    display: flex;
    align-items: center;
    gap: var(--mj-space-2, 0.5rem);
    min-width: 0;
  }
  .ref-widget-icon {
    color: var(--mj-brand-primary);
    font-size: 0.9rem;
    flex-shrink: 0;
  }
  .ref-widget-title {
    margin: 0;
    font-size: var(--mj-text-sm, 0.9rem);
    font-weight: 600;
    color: var(--mj-text-primary);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .ref-widget-header-actions {
    display: flex;
    align-items: center;
    gap: var(--mj-space-1-5, 0.375rem);
    flex-shrink: 0;
  }
  .ref-widget-body {
    flex: 1 1 auto;
    min-height: 0;
    overflow: auto;
    padding: var(--mj-space-3, 0.75rem) var(--mj-space-3-5, 0.875rem);
    display: flex;
    flex-direction: column;
    gap: var(--mj-space-2-5, 0.625rem);
  }
  .ref-widget-state,
  .ref-widget-empty {
    margin: 0;
    padding: var(--mj-space-4, 1rem) 0;
    color: var(--mj-text-secondary);
    font-size: 0.84rem;
    display: flex;
    align-items: center;
    gap: var(--mj-space-2, 0.5rem);
  }
  .ref-widget-error {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--mj-space-2, 0.5rem);
    padding: var(--mj-space-2-5, 0.625rem);
    border-radius: var(--mj-radius-sm, 6px);
    background: var(--mj-status-error-bg);
    color: var(--mj-status-error-text);
    border: 1px solid var(--mj-status-error-border, var(--mj-status-error));
    font-size: 0.82rem;
  }
  .ref-kpi-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(112px, 1fr));
    gap: var(--mj-space-2, 0.5rem);
  }
  .ref-kpi-card {
    display: flex;
    flex-direction: column;
    gap: 0.15rem;
    padding: var(--mj-space-2-5, 0.625rem);
    border: 1px solid var(--mj-border-default);
    border-radius: var(--mj-radius-sm, 6px);
    background: var(--mj-bg-surface-sunken, var(--mj-bg-page));
    text-align: left;
  }
  .ref-kpi-card--action {
    cursor: pointer;
  }
  .ref-kpi-card--action:hover {
    background: var(--mj-bg-surface-hover);
    border-color: var(--mj-brand-primary);
  }
  .ref-kpi-label {
    font-size: 0.72rem;
    color: var(--mj-text-secondary);
    line-height: 1.25;
  }
  .ref-kpi-value {
    font-size: 1.15rem;
    font-weight: 700;
    color: var(--mj-text-primary);
    line-height: 1.2;
  }
  .ref-list {
    display: flex;
    flex-direction: column;
    gap: var(--mj-space-2, 0.5rem);
  }
  .ref-list-row {
    display: flex;
    flex-direction: column;
    gap: 0.25rem;
    padding: var(--mj-space-2-5, 0.625rem);
    border: 1px solid var(--mj-border-default);
    border-radius: var(--mj-radius-sm, 6px);
    background: var(--mj-bg-surface-card, var(--mj-bg-surface));
    cursor: pointer;
    text-align: left;
    width: 100%;
    color: inherit;
    font-family: inherit;
  }
  .ref-list-row:hover {
    background: var(--mj-bg-surface-hover);
    border-color: var(--mj-brand-primary);
  }
  .ref-list-row:focus-visible {
    outline: 2px solid var(--mj-border-focus, var(--mj-brand-primary));
    outline-offset: 2px;
  }
  .ref-row-top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--mj-space-2, 0.5rem);
  }
  .ref-row-title {
    font-size: 0.85rem;
    font-weight: 600;
    color: var(--mj-text-primary);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .ref-row-meta {
    font-size: 0.76rem;
    color: var(--mj-text-secondary);
    display: flex;
    flex-wrap: wrap;
    gap: var(--mj-space-2, 0.5rem);
  }
  .ref-badge {
    display: inline-flex;
    align-items: center;
    padding: 0.1rem 0.45rem;
    border-radius: 999px;
    font-size: 0.7rem;
    font-weight: 600;
    background: var(--mj-status-info-bg);
    color: var(--mj-status-info-text);
    border: 1px solid var(--mj-status-info-border, var(--mj-border-default));
    white-space: nowrap;
  }
  .ref-badge[data-tone="success"] {
    background: var(--mj-status-success-bg);
    color: var(--mj-status-success-text);
    border-color: var(--mj-status-success-border, var(--mj-status-success));
  }
  .ref-badge[data-tone="warning"] {
    background: var(--mj-status-warning-bg);
    color: var(--mj-status-warning-text);
    border-color: var(--mj-status-warning-border, var(--mj-status-warning));
  }
  .ref-badge[data-tone="error"] {
    background: var(--mj-status-error-bg);
    color: var(--mj-status-error-text);
    border-color: var(--mj-status-error-border, var(--mj-status-error));
  }
  .ref-table-wrap {
    overflow-x: auto;
    min-width: 0;
  }
  .ref-table {
    width: 100%;
    border-collapse: collapse;
    font-size: 0.8rem;
  }
  .ref-table th,
  .ref-table td {
    padding: 0.4rem 0.5rem;
    border-bottom: 1px solid var(--mj-border-subtle, var(--mj-border-default));
    text-align: left;
    vertical-align: middle;
  }
  .ref-table th {
    font-size: 0.72rem;
    font-weight: 600;
    color: var(--mj-text-secondary);
    white-space: nowrap;
  }
  .ref-meta-strip {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: var(--mj-space-2, 0.5rem);
    font-size: 0.78rem;
    color: var(--mj-text-secondary);
  }
  .ref-pill-group {
    display: flex;
    gap: 0.3rem;
    flex-wrap: wrap;
  }
  .ref-period-btn {
    padding: 0.2rem 0.55rem;
    border-radius: var(--mj-radius-sm, 6px);
    border: 1px solid var(--mj-border-default);
    background: var(--mj-bg-surface);
    color: var(--mj-text-secondary);
    font-size: 0.74rem;
    font-weight: 600;
    cursor: pointer;
  }
  .ref-period-btn.active {
    background: var(--mj-brand-primary);
    color: var(--mj-brand-on-primary, var(--mj-text-inverse));
    border-color: var(--mj-brand-primary);
  }
  .ref-bar-list {
    display: flex;
    flex-direction: column;
    gap: 0.4rem;
  }
  .ref-bar-row {
    display: grid;
    grid-template-columns: 88px 1fr 56px;
    align-items: center;
    gap: 0.5rem;
    font-size: 0.78rem;
  }
  .ref-bar-track {
    height: 8px;
    border-radius: 999px;
    background: var(--mj-bg-surface-sunken, var(--mj-border-default));
    overflow: hidden;
  }
  .ref-bar-fill {
    height: 100%;
    border-radius: 999px;
    background: var(--mj-brand-primary);
  }
  .ref-bar-value {
    text-align: right;
    color: var(--mj-text-secondary);
    font-variant-numeric: tabular-nums;
  }
  .ref-footer-action {
    display: flex;
    justify-content: flex-end;
    padding-top: 0.15rem;
  }
  .ref-link-btn {
    padding: 0;
    border: none;
    background: transparent;
    color: var(--mj-brand-primary);
    font-weight: 600;
    font-size: inherit;
    font-family: inherit;
    cursor: pointer;
    text-align: left;
  }
  .ref-link-btn:hover {
    text-decoration: underline;
  }
`;

/**
 * Shared `BaseDashboardPart` host adapter for compiled BizApps Referrals widgets.
 */
@Directive()
export abstract class ReferralsDashboardWidgetPartBase
  extends BaseDashboardPart
  implements CompiledWidgetComponentInstance
{
  private _widgetHostProps: WidgetHostProps | null = null;
  private _userStateScope: string | null = null;

  protected readonly navigationService = TryInjectOptional(NavigationService);

  protected abstract readonly defaultTitle: string;
  protected abstract readonly defaultSizeClass: WidgetSizeClass;
  public abstract readonly HeaderIcon: string;

  @Input()
  public set WidgetHostProps(value: WidgetHostProps | null) {
    if (this._widgetHostProps === value) {
      return;
    }
    this._widgetHostProps = value;
    this.cdr?.markForCheck();
  }
  public get WidgetHostProps(): WidgetHostProps | null {
    return this._widgetHostProps;
  }

  @Input()
  public set UserStateScope(value: string | null) {
    this._userStateScope = value;
  }
  public get UserStateScope(): string | null {
    return this._userStateScope;
  }

  @Output() UserSettingsChanged = new EventEmitter<JsonObject>();

  constructor() {
    super(inject(ChangeDetectorRef));
  }

  public get SurfaceKind(): WidgetSurface {
    return this._widgetHostProps?.surface ?? 'dashboard';
  }

  public get SizeClass(): WidgetSizeClass {
    return NormalizeReferralsWidgetSizeClass(this._widgetHostProps?.sizeClass, this.defaultSizeClass);
  }

  public get PlacementId(): string {
    return this._widgetHostProps?.placementId || this.Panel?.id || '';
  }

  public get WidgetTitle(): string {
    const panelTitle = this.Panel?.title?.trim();
    return panelTitle || this.defaultTitle;
  }

  public get IsReadOnly(): boolean {
    return Boolean(this._widgetHostProps?.hostContext?.isReadOnly);
  }

  public ReadConfiguredValue(key: string): JsonValue | undefined {
    const userSettings = this._widgetHostProps?.userSettings;
    if (userSettings && Object.prototype.hasOwnProperty.call(userSettings, key)) {
      return userSettings[key];
    }
    const rawProps = this.Panel?.config?.['props'];
    if (rawProps !== undefined && IsJsonObject(rawProps) && Object.prototype.hasOwnProperty.call(rawProps, key)) {
      return rawProps[key];
    }
    return undefined;
  }

  public ReadTrimmedStringSetting(key: string): string | null {
    const value = this.ReadConfiguredValue(key);
    if (typeof value === 'string') {
      const trimmed = value.trim();
      return trimmed.length > 0 ? trimmed : null;
    }
    return null;
  }

  public OpenEntityRecord(
    entityName: string,
    recordId: string,
    openInNewTab = false,
  ): void {
    if (!recordId) {
      return;
    }
    if (this.Panel && this.NavigationRequested.observers.length > 0) {
      this.RequestOpenEntityRecord(entityName, recordId, 'view', openInNewTab);
      return;
    }
    if (this._widgetHostProps?.onOpenRecord) {
      void this._widgetHostProps.onOpenRecord({
        entityName,
        primaryKey: [{ fieldName: 'ID', value: recordId }],
        openMode: openInNewTab ? 'tab' : 'default',
      });
      return;
    }
    if (this.navigationService) {
      this.navigationService.OpenEntityRecord(entityName, CompositeKey.FromID(recordId));
      return;
    }
    try {
      SharedService.Instance.OpenEntityRecord(entityName, CompositeKey.FromID(recordId));
    } catch {
      // Safe no-op in headless test hosts without Explorer services.
    }
  }

  public OpenReferralRequest(requestId: string): void {
    this.EmitPartEvent('requestSelected', { referralRequestId: requestId });
    this.OpenEntityRecord(REFERRALS_ENTITIES.ReferralRequests, requestId);
  }

  public OpenProfessionalProfile(profileId: string): void {
    this.EmitPartEvent('profileSelected', { professionalProfileId: profileId });
    this.OpenEntityRecord(REFERRALS_ENTITIES.ProfessionalProfiles, profileId);
  }

  public OpenAppNavItem(navItemName: string, queryParams?: Record<string, string>): void {
    if (this.Panel && this.NavigationRequested.observers.length > 0) {
      this.RequestOpenNavItem(navItemName, REFERRALS_APP_NAME, queryParams, false);
      return;
    }
    if (this.navigationService) {
      void this.navigationService.SwitchToApp(REFERRALS_APP_NAME, navItemName, queryParams);
    }
  }

  protected NotifyHost(
    message: string,
    severity: WidgetNotificationSeverity = 'info',
    hideAfterMs = 3500,
  ): void {
    if (this._widgetHostProps?.onNotify) {
      this._widgetHostProps.onNotify({ message, severity, hideAfterMs });
      return;
    }
    try {
      SharedService.Instance.CreateSimpleNotification(
        message,
        severity === 'none' ? 'info' : severity,
        hideAfterMs,
      );
    } catch {
      // Safe no-op in headless test hosts.
    }
  }
}

/**
 * Shared live data-loading base class for Referrals widgets.
 *
 * Uses race-safe generation tracking and re-reads automatically when the active
 * provider, user, or widget configuration changes.
 */
@Directive()
export abstract class ReferralsLiveWidgetPart<T>
  extends ReferralsDashboardWidgetPartBase
  implements DoCheck
{
  public Data: T | null = null;
  public abstract readonly EmptyText: string;

  private initialized = false;
  private generation = 0;
  private lastProvider: IMetadataProvider | null = null;
  private lastUserId: string | null = null;
  private lastConfigSignature = '';

  protected abstract read(reader: ReferralsWidgetReader): Promise<T | null>;

  protected getConfigSignature(): string {
    return '';
  }

  protected override initialize(): void {
    this.initialized = true;
    void this.loadContent();
  }

  protected override onPanelChanged(
    newPanel: DashboardPanel | null,
    oldPanel: DashboardPanel | null,
  ): void {
    super.onPanelChanged(newPanel, oldPanel);
    this.cdr?.markForCheck();
  }

  protected override cleanup(): void {
    this.initialized = false;
    this.generation++;
  }

  public ngDoCheck(): void {
    if (this.initialized && this.hasContextChanged()) {
      void this.loadContent();
    }
  }

  private hasContextChanged(): boolean {
    const provider = this.ProviderToUse;
    const userId = provider?.CurrentUser?.ID ?? null;
    const configSig = this.getConfigSignature();
    return (
      provider !== this.lastProvider ||
      userId !== this.lastUserId ||
      configSig !== this.lastConfigSignature
    );
  }

  public override async loadContent(): Promise<void> {
    const currentGen = ++this.generation;
    const provider = this.ProviderToUse;
    this.lastProvider = provider;
    this.lastUserId = provider?.CurrentUser?.ID ?? null;
    this.lastConfigSignature = this.getConfigSignature();

    this.IsLoading = true;
    this.ErrorMessage = null;
    this.Data = null;
    this.cdr?.markForCheck();

    try {
      if (!provider || !provider.CurrentUser?.ID) {
        throw new Error('Sign in to load this widget.');
      }
      if (!IsRunViewCapableProvider(provider)) {
        throw new Error('Active provider does not support loading widget data.');
      }
      const nextData = await this.read(new ReferralsWidgetReader(provider));
      if (currentGen === this.generation && !this.hasContextChanged()) {
        this.Data = nextData;
      }
    } catch (error) {
      if (currentGen === this.generation) {
        this.ErrorMessage =
          error instanceof Error && error.message ? error.message : 'Could not load this widget.';
      }
    } finally {
      if (currentGen === this.generation) {
        this.IsLoading = false;
        this.cdr?.markForCheck();
      }
    }
  }

  public Reload(): void {
    void this.loadContent();
  }
}
