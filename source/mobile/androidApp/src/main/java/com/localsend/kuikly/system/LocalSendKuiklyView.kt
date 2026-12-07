package com.localsend.kuikly.system

import android.content.Context
import com.tencent.kuikly.core.render.android.expand.KuiklyBaseView
import com.tencent.kuikly.core.render.android.IKuiklyRenderExport

class LocalSendKuiklyView(context: Context) : KuiklyBaseView(context) {
    override fun registerExternalModule(kuiklyRenderExport: IKuiklyRenderExport) {
        super.registerExternalModule(kuiklyRenderExport)
        kuiklyRenderExport.moduleExport("LocalSendModule") { LocalSendSystemModule(context) }
    }
}
