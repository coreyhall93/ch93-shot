<?php
/**
 * Plugin Name: CH93 Shot source for PressShot
 * Description: Lets CH93 Shot register uploaded media in the PressShot Library.
 * Version: 1.0.0
 * License: GPL-2.0-or-later
 */

defined( 'ABSPATH' ) || exit;

add_filter(
	'pressshot_shot_sources',
	static function ( $sources ) {
		if ( ! in_array( 'ch93-shot', $sources, true ) ) {
			$sources[] = 'ch93-shot';
		}
		return $sources;
	}
);
