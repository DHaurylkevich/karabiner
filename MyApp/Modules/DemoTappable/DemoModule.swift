struct DemoModule: ModuleContainer {
    let items: [ any MenuItem]
    
    init(service: DemoService = DemoService()){
        items = [DemoButton(service: service)]
    }
}
