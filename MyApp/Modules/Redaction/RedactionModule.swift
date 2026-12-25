struct RedactionModule: ModuleContainer {
    let items: [ any MenuItem]
    
    init(service: RedactionService = RedactionService()){
        items = [RedactionButton(service: service)]
    }
}
