import type {AssistantMessage} from '@earendil-works/pi-ai'
import type {ExtensionAPI} from '@earendil-works/pi-coding-agent'

/**
 * Model calls that an extension makes itself, through
 * `modelRegistry.complete()` or a child `pi`, never reach the session, so the
 * footer, `/session` and `/total-cost` would leave their cost out.
 */
export function recordUsage(
	pi: Pick<ExtensionAPI, 'appendUsage'>,
	kind: string,
	message: AssistantMessage,
	note?: string,
): void {
	pi.appendUsage({
		kind,
		provider: message.provider,
		// The same choice pi makes for its own cache-warming entries.
		model: message.responseModel ?? message.model,
		usage: message.usage,
		note,
	})
}
