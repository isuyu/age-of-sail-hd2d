# 旅馆海港资料与城内直达共用一张只读卡，首都也可查看。
class_name LodgePortInfoFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	await PortInfoCard.open(ctx, port_id)
	return d.result()
