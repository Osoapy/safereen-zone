package com.safereenzone.safereen_hub.update

import androidx.core.content.FileProvider

/** Subclasse própria para não colidir com os FileProviders de plugins. */
class UpdateFileProvider : FileProvider()
