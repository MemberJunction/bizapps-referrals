import {
  RunView,
  type IMetadataProvider,
  type IRunViewProvider,
  type RunViewParams,
  type RunViewResult,
} from '@memberjunction/core';

/**
 * Narrow provider contract required by Referrals dashboard widget readers.
 */
export type ReferralsWidgetProvider = IMetadataProvider & IRunViewProvider;

/**
 * Type guard verifying a metadata provider also supports `RunView` / `RunViews`.
 */
export function IsRunViewCapableProvider(
  provider: IMetadataProvider | null | undefined,
): provider is ReferralsWidgetProvider {
  return (
    provider != null &&
    typeof (provider as Partial<IRunViewProvider>).RunView === 'function' &&
    typeof (provider as Partial<IRunViewProvider>).RunViews === 'function'
  );
}

/**
 * Provider-scoped query helper for Referrals dashboard widgets.
 *
 * Ensures every read runs against the active host provider and user without
 * falling back to global state across user switches.
 */
export class ReferralsWidgetReader {
  private readonly runView: RunView;

  constructor(public readonly Provider: ReferralsWidgetProvider) {
    this.runView = RunView.FromMetadataProvider(Provider);
  }

  public get CurrentUser() {
    return this.Provider.CurrentUser;
  }

  public get CurrentUserId(): string | null {
    return this.Provider.CurrentUser?.ID ?? null;
  }

  public async RunSingle<T>(params: RunViewParams): Promise<T[]> {
    const result: RunViewResult<T> = await this.runView.RunView<T>(params, this.CurrentUser);
    if (!result.Success) {
      throw new Error(result.ErrorMessage || `Failed to load ${params.EntityName}.`);
    }
    return result.Results ?? [];
  }

  public async RunBatch(params: RunViewParams[]): Promise<RunViewResult[]> {
    const results = await this.runView.RunViews(params, this.CurrentUser);
    for (let i = 0; i < results.length; i++) {
      const res = results[i];
      if (!res?.Success) {
        const entityName = params[i]?.EntityName ?? 'widget data';
        throw new Error(res?.ErrorMessage || `Failed to load ${entityName}.`);
      }
    }
    return results;
  }
}
